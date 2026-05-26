# frozen_string_literal: true

require "fileutils"
require "ffi"

module TextFlow
  class Doctor
    SAMPLE_RATE = 16_000
    CHANNELS = 1
    BYTES_PER_SAMPLE = 2

    def initialize(config)
      @config = config
      @ok = true
    end

    def run(audio: false)
      check("Ruby #{RUBY_VERSION}") { Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.1") }
      check_command("wl-copy", "sudo apt install wl-clipboard")
      check_command("wl-paste", "sudo apt install wl-clipboard")
      check_command("parec", "sudo apt install pulseaudio-utils")
      check_command("pactl", "sudo apt install pulseaudio-utils")
      check_library("libayatana-appindicator3", ["ayatana-appindicator3", "libayatana-appindicator3.so.1"],
                    "sudo apt install libayatana-appindicator3-1")
      check("OpenAI API key configured") { !@config.api_key.to_s.empty? }
      warn_check("Wayland session detected") { ENV["XDG_SESSION_TYPE"] == "wayland" || ENV.key?("WAYLAND_DISPLAY") }
      info("Default audio source", default_source || "unknown")
      info("Configured audio source", audio_source)
      audio_check if audio
      @ok ? 0 : 1
    end

    private

    def check(label)
      if yield
        pass(label)
      else
        fail(label)
      end
    rescue StandardError => e
      fail("#{label}: #{e.message}")
    end

    def warn_check(label)
      if yield
        pass(label)
      else
        warn_line(label)
      end
    rescue StandardError => e
      warn_line("#{label}: #{e.message}")
    end

    def check_command(command, install_hint)
      check("#{command} installed") { command_path(command) }
      info("Install hint", install_hint) unless command_path(command)
    end

    def check_library(label, names, install_hint)
      check("#{label} available") { library_available?(names) }
      info("Install hint", install_hint) unless library_available?(names)
    end

    def audio_check
      source = audio_source
      path = File.join(Dir.tmpdir, "textflow-doctor-#{$$}.raw")
      FileUtils.rm_f(path)

      command = [
        command_path("parec"),
        "--device=#{source}",
        "--raw",
        "--format=s16le",
        "--channels=#{CHANNELS}",
        "--rate=#{SAMPLE_RATE}"
      ]

      info("Audio test", "recording 4 seconds from #{source}; speak now")
      pid = Process.spawn(*command, out: path, err: File::NULL, pgroup: true)
      sleep 4
      stop_process(pid)

      bytes = File.exist?(path) ? File.size(path) : 0
      peak = raw_peak_sample(path)
      expected = SAMPLE_RATE * CHANNELS * BYTES_PER_SAMPLE * 2
      info("Audio bytes", bytes.to_s)
      info("Audio peak", peak.to_s)
      check("Audio source emits data") { bytes >= expected }
      check("Audio source is not silent") { peak >= 32 }
    ensure
      FileUtils.rm_f(path) if path
    end

    def audio_source
      source = @config.fetch("audio", "source").to_s.strip
      source.empty? || source == "auto" ? (default_source || "@DEFAULT_SOURCE@") : source
    end

    def default_source
      pactl = command_path("pactl")
      return nil unless pactl

      IO.popen([pactl, "get-default-source"], &:read).to_s.strip
    rescue SystemCallError
      nil
    end

    def command_path(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |dir|
        path = File.join(dir, name)
        return path if File.executable?(path) && !File.directory?(path)
      end
      nil
    end

    def library_available?(names)
      mod = Module.new do
        extend FFI::Library
      end
      mod.ffi_lib(names)
      true
    rescue LoadError
      false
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

    def stop_process(pid)
      Process.kill("INT", -pid)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
      loop do
        return if Process.waitpid(pid, Process::WNOHANG)

        break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

        sleep 0.05
      end
      Process.kill("TERM", -pid)
      Process.waitpid(pid)
    rescue Errno::ECHILD, Errno::ESRCH
      nil
    end

    def pass(label)
      puts "OK    #{label}"
    end

    def fail(label)
      @ok = false
      puts "FAIL  #{label}"
    end

    def warn_line(label)
      puts "WARN  #{label}"
    end

    def info(label, value)
      puts "INFO  #{label}: #{value}"
    end
  end
end
