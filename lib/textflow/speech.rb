# frozen_string_literal: true

require "fileutils"
require "securerandom"
require "shellwords"
require "time"
require "timeout"
require "tmpdir"
require "yaml"

require_relative "log"
require_relative "status"

module TextFlow
  class Speech
    STATE_FILE = "recording.yml"
    SAMPLE_RATE = 16_000
    CHANNELS = 1
    BITS_PER_SAMPLE = 16
    BYTES_PER_SAMPLE = BITS_PER_SAMPLE / 8
    MIN_AUDIO_BYTES = SAMPLE_RATE * CHANNELS * BYTES_PER_SAMPLE / 2
    MIN_PEAK_SAMPLE = 32

    def initialize(config, llm, clipboard)
      @config = config
      @llm = llm
      @clipboard = clipboard
    end

    def toggle
      if (state = current_recording)
        stop_and_process(state)
      else
        start_recording
      end
    end

    private

    def start_recording
      plan = recording_plan
      command = plan.fetch("command")
      Log.info("Recorder command: #{command.shelljoin}")
      Log.info("Recorder source: #{plan["source"]}") if plan["source"]
      pid = Process.spawn(
        *command,
        out: plan.fetch("stdout", File::NULL),
        err: File::NULL,
        pgroup: true
      )
      File.write(
        state_path,
        plan.merge(
          "pid" => pid,
          "started_at" => Time.now.utc.iso8601
        ).to_yaml
      )
      Status.update(@config, "dictate", "Listening ...")
      Log.info("Listening ... pid=#{pid} audio_path=#{plan.fetch("path")}")
    rescue StandardError => e
      signal_process_group("TERM", pid) if pid
      cleanup_recording_files(plan) if plan
      raise "Could not start recorder: #{e.message}"
    end

    def stop_and_process(state)
      clear_state
      started_at = parse_time(state["started_at"])
      duration = started_at ? (Time.now.utc - started_at).round(2) : nil
      Log.info("Stopping recorder pid=#{state.fetch("pid")} duration=#{duration || "unknown"}s")
      stop_process_group(state.fetch("pid"))

      audio_path = prepare_audio_file(state)

      Status.update(@config, "dictate", "Transcribing ...")
      Log.info("Transcribing ...")
      transcript = @llm.transcribe(audio_path)
      Log.content("Transcript", transcript)
      if transcript.strip.empty?
        FileUtils.rm_f(audio_path)
        Status.idle(@config)
        Log.info("No speech was transcribed.")
        return
      end

      Log.info("Cleaning transcript #{Log.describe_text(transcript)}")
      cleaned = @llm.clean_transcript(transcript)
      Log.content("Cleaned transcript", cleaned)
      Log.info("Writing dictation to clipboard")
      Log.content("Clipboard output", cleaned)
      @clipboard.write_text(cleaned)
      Log.info("Done")
    ensure
      Status.idle(@config)
      cleanup_recording_files(state) if state
    end

    def current_recording
      return nil unless File.exist?(state_path)

      state = YAML.safe_load_file(state_path, aliases: false)
      return nil unless state.is_a?(Hash) && state["pid"] && state["path"]

      pid = state["pid"].to_i
      return state if process_alive?(pid)

      cleanup_recording_files(state)
      clear_state
      nil
    end

    def stop_process_group(pid)
      signal_process_group("INT", pid)
      wait_for_exit(pid, 3)
    rescue Timeout::Error
      signal_process_group("TERM", pid)
      begin
        wait_for_exit(pid, 2)
      rescue Timeout::Error
        signal_process_group("KILL", pid)
        wait_for_exit(pid, 2)
      end
    end

    def wait_for_exit(pid, seconds)
      deadline = monotonic_now + seconds
      loop do
        begin
          return if Process.waitpid(pid, Process::WNOHANG)
        rescue Errno::ECHILD
          return
        end

        raise Timeout::Error if monotonic_now >= deadline

        sleep(0.05)
      end
    end

    def signal_process_group(signal, pid)
      Process.kill(signal, -pid)
    rescue Errno::ESRCH
      nil
    end

    def process_alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    end

    def clear_state
      FileUtils.rm_f(state_path)
    end

    def state_path
      @config.state_path(STATE_FILE)
    end

    def recording_plan
      audio_path = File.join(Dir.tmpdir, "textflow-#{SecureRandom.hex}.wav")
      recorder = @config.fetch("audio", "recorder")
      unless recorder == "auto"
        return {
          "command" => custom_recorder_command(recorder, audio_path),
          "format" => "file",
          "path" => audio_path
        }
      end

      parec = command_path("parec")
      raise "No recorder found. Install pulseaudio-utils for parec." unless parec

      raw_path = audio_path.sub(/\.wav\z/, ".raw")
      source = audio_source
      {
        "command" => [
          parec,
          "--device=#{source}",
          "--raw",
          "--format=s16le",
          "--channels=#{CHANNELS}",
          "--rate=#{SAMPLE_RATE}"
        ],
        "format" => "s16le",
        "path" => audio_path,
        "raw_path" => raw_path,
        "stdout" => raw_path,
        "source" => source
      }
    end

    def custom_recorder_command(recorder, audio_path)
      parts =
        case recorder
        when String
          Shellwords.split(recorder)
        when Array
          recorder.map(&:to_s)
        else
          raise "audio.recorder must be \"auto\", a command string, or an array."
        end

      raise "audio.recorder cannot be empty." if parts.empty?

      parts.map { |part| part.gsub("{path}", audio_path) }
    end

    def prepare_audio_file(state)
      case state["format"]
      when "s16le"
        raw_path = state.fetch("raw_path")
        raw_size = file_size(raw_path)
        peak = raw_peak_sample(raw_path)
        Log.info("Recorded raw audio: path=#{raw_path} exists=#{File.exist?(raw_path)} bytes=#{raw_size} peak=#{peak}")

        raise "Recording produced no audio. Recorder wrote #{raw_size} bytes." if raw_size < MIN_AUDIO_BYTES
        raise "Recording is silent. Check audio source #{state["source"].inspect}." if peak < MIN_PEAK_SAMPLE

        audio_path = state.fetch("path")
        write_wav(raw_path, audio_path)
        Log.info("Prepared WAV: path=#{audio_path} bytes=#{file_size(audio_path)}")
        audio_path
      else
        audio_path = state.fetch("path")
        audio_size = file_size(audio_path)
        Log.info("Recorded audio file: path=#{audio_path} exists=#{File.exist?(audio_path)} bytes=#{audio_size}")
        raise "Recording produced no audio. Recorder wrote #{audio_size} bytes." if audio_size < MIN_AUDIO_BYTES

        audio_path
      end
    end

    def audio_source
      configured = ENV["TEXTFLOW_AUDIO_SOURCE"].to_s.strip
      configured = @config.fetch("audio", "source").to_s.strip if configured.empty?
      return "@DEFAULT_SOURCE@" if configured.casecmp("default").zero?
      return configured unless configured.empty? || configured == "auto"

      source = default_source
      raise "Could not determine an audio source. Set audio.source in ~/.config/textflow/config.yml." if source.to_s.empty?

      source
    end

    def default_source
      pactl = command_path("pactl")
      return "@DEFAULT_SOURCE@" unless pactl

      source = IO.popen([pactl, "get-default-source"], &:read).to_s.strip
      source.empty? ? "@DEFAULT_SOURCE@" : source
    rescue SystemCallError
      "@DEFAULT_SOURCE@"
    end

    def write_wav(raw_path, audio_path)
      data_size = File.size(raw_path)
      byte_rate = SAMPLE_RATE * CHANNELS * BYTES_PER_SAMPLE
      block_align = CHANNELS * BYTES_PER_SAMPLE

      File.open(audio_path, "wb") do |output|
        output.write("RIFF")
        output.write([36 + data_size].pack("V"))
        output.write("WAVE")
        output.write("fmt ")
        output.write([16, 1, CHANNELS, SAMPLE_RATE, byte_rate, block_align, BITS_PER_SAMPLE].pack("VvvVVvv"))
        output.write("data")
        output.write([data_size].pack("V"))
        File.open(raw_path, "rb") { |input| IO.copy_stream(input, output) }
      end
    end

    def raw_peak_sample(path)
      return 0 unless File.exist?(path)

      peak = 0
      File.open(path, "rb") do |file|
        while (chunk = file.read(32_768))
          chunk.unpack("s<*").each do |sample|
            value = sample.abs
            peak = value if value > peak
          end
        end
      end
      peak
    end

    def file_size(path)
      File.exist?(path) ? File.size(path) : 0
    end

    def cleanup_recording_files(state)
      FileUtils.rm_f(state["path"]) if state["path"]
      FileUtils.rm_f(state["raw_path"]) if state["raw_path"]
    end

    def command_path(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |dir|
        path = File.join(dir, name)
        return path if File.executable?(path) && !File.directory?(path)
      end
      nil
    end

    def parse_time(value)
      return nil if value.to_s.empty?

      Time.parse(value)
    rescue ArgumentError
      nil
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
