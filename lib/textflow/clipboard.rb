# frozen_string_literal: true

require "open3"

require_relative "log"

module TextFlow
  class Clipboard
    def initialize(config)
      @config = config
    end

    def read_text
      read_clipboard
    end

    def write_text(text)
      write_clipboard(text)
    end

    private

    def read_clipboard
      require_command!("wl-paste", "Install wl-clipboard for Wayland clipboard access.")

      Log.info("Clipboard: running wl-paste")
      out, status = Open3.capture2e("wl-paste", "--no-newline")
      if status.success?
        Log.info("Clipboard: read #{describe_text(out)}")
        return out
      end

      Log.info("Clipboard: wl-paste returned #{status.exitstatus}: #{out.strip}")
      ""
    end

    def write_clipboard(text)
      require_command!("wl-copy", "Install wl-clipboard for Wayland clipboard access.")

      Log.info("Clipboard: running wl-copy with #{describe_text(text)}")
      write_command(["wl-copy"], text)
    end

    def write_command(argv, input)
      Open3.popen3(*argv) do |stdin, _stdout, stderr, wait_thread|
        stdin.write(input)
        stdin.close
        status = wait_thread.value
        Log.info("#{argv.first}: exited #{status.exitstatus}")
        raise "#{argv.first} failed: #{stderr.read.strip}" unless status.success?
      end
    end

    def command?(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |dir|
        path = File.join(dir, name)
        File.executable?(path) && !File.directory?(path)
      end
    end

    def require_command!(name, message)
      return if command?(name)

      raise message
    end

    def describe_text(text)
      Log.describe_text(text)
    end
  end
end
