# frozen_string_literal: true

require "fileutils"
require "optparse"
require "rbconfig"
require "shellwords"

require_relative "actions"
require_relative "config"
require_relative "log"

module TextFlow
  class CLI
    def initialize(argv)
      @argv = argv.dup
      @config_path = nil
      @debug = false
    end

    def run
      parse_global_options
      command = @argv.shift

      case command
      when "run"
        enable_terminal_logs
        require_relative "daemon"
        Daemon.new(load_config).run
      when "translate"
        config = load_config
        enable_action_logs(config)
        Actions.new(config).translate_selection
      when "fix"
        config = load_config
        enable_action_logs(config)
        Actions.new(config).fix_selection
      when "dictate-toggle"
        config = load_config
        enable_action_logs(config)
        Actions.new(config).dictate_toggle
      when "init-config"
        init_config
      when "install-service"
        install_service
      when "doctor"
        return doctor
      when "config-path"
        puts(Config.default_path)
      when "help", nil
        puts(help)
      else
        warn("Unknown command: #{command}")
        puts(help)
        return 2
      end

      0
    rescue StandardError => e
      warn("textflow: #{e.message}")
      warn(e.backtrace.join("\n")) if @debug || ENV["TEXTFLOW_DEBUG"] == "1"
      1
    end

    private

    def parse_global_options
      parser = OptionParser.new do |opts|
        opts.banner = "Usage: textflow [--config PATH] COMMAND [options]"
        opts.on("--config PATH", "Config file path") { |path| @config_path = path }
        opts.on("--debug", "Print debug logs, including clipboard and transcript content") { @debug = true }
      end
      parser.order!(@argv)
    end

    def load_config
      Config.load(@config_path)
    end

    def enable_terminal_logs
      Log.enable! if $stderr.tty? || ENV["TEXTFLOW_LOGS"] == "1"
      Log.enable_content! if @debug
    end

    def enable_action_logs(config)
      Log.enable_file!(config.state_path("textflow.log"))
      Log.enable!
      Log.enable_content! if @debug
      Log.info("Log file: #{config.state_path("textflow.log")}")
    end

    def init_config
      force = false
      OptionParser.new do |opts|
        opts.on("--force", "Overwrite the existing config") { force = true }
      end.parse!(@argv)

      path = Config.ensure_file(@config_path, force: force)
      env_path = Config.env_path
      unless File.exist?(env_path)
        FileUtils.mkdir_p(File.dirname(env_path))
        File.write(env_path, "# OPENAI_API_KEY=sk-...\n")
        File.chmod(0o600, env_path)
      end
      puts(path)
      puts(env_path)
    end

    def install_service
      enable = false
      OptionParser.new do |opts|
        opts.on("--enable", "Enable and start the systemd user service") { enable = true }
      end.parse!(@argv)

      path = write_service
      puts(path)
      if enable
        system("systemctl", "--user", "daemon-reload") || raise("systemctl daemon-reload failed")
        system("systemctl", "--user", "enable", "--now", "textflow.service") ||
          raise("systemctl enable --now failed")
      end
    end

    def write_service
      systemd_dir = File.join(Dir.home, ".config", "systemd", "user")
      FileUtils.mkdir_p(systemd_dir)

      root = File.expand_path("../..", __dir__)
      executable = File.join(root, "bin", "textflow")
      bundle = Gem.bin_path("bundler", "bundle")
      command = [
        RbConfig.ruby,
        bundle,
        "exec",
        executable
      ]
      command.concat(["--config", @config_path]) if @config_path
      command << "run"

      service_path = File.join(systemd_dir, "textflow.service")
      File.write(
        service_path,
        <<~SERVICE
          [Unit]
          Description=TextFlow tray app
          After=graphical-session.target

          [Service]
          Type=simple
          WorkingDirectory=#{root}
          EnvironmentFile=-%h/.config/textflow/env
          ExecStart=#{command.shelljoin}
          Restart=on-failure
          RestartSec=2

          [Install]
          WantedBy=default.target
        SERVICE
      )
      service_path
    end

    def help
      <<~HELP
        Usage: textflow [--config PATH] COMMAND

        Commands:
          run               Run the tray dropdown
          translate         Translate clipboard text and copy the result
          fix               Rewrite clipboard text and copy the result
          dictate-toggle    Start/stop recording, transcribe, clean, and copy
          init-config       Create ~/.config/textflow/config.yml and env
          install-service   Install a systemd user service
          doctor            Check system dependencies and configuration
          config-path       Print the default config path
      HELP
    end

    def doctor
      audio = false
      OptionParser.new do |opts|
        opts.on("--audio", "Record a short sample from the configured microphone") { audio = true }
      end.parse!(@argv)

      require_relative "doctor"
      Doctor.new(load_config).run(audio: audio)
    end
  end
end
