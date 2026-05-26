# frozen_string_literal: true

require "fileutils"
require "yaml"

module TextFlow
  class Config
    DEFAULT = {
      "text" => {
        "target_language" => "English"
      },
      "ai" => {
        "api_key_env" => "OPENAI_API_KEY",
        "openai_api_base" => nil,
        "model" => "gpt-4o-mini",
        "temperature" => 0.2,
        "timeout_seconds" => 60
      },
      "audio" => {
        "recorder" => "auto",
        "source" => "@DEFAULT_SOURCE@",
        "transcription_model" => "gpt-4o-mini-transcribe",
        "language" => nil
      },
      "status_icon" => {
        "enabled" => true,
        "poll_interval_seconds" => 0.25
      }
    }.freeze

    attr_reader :data, :path

    def self.default_path
      base = ENV.fetch("XDG_CONFIG_HOME", File.join(Dir.home, ".config"))
      File.join(base, "textflow", "config.yml")
    end

    def self.env_path
      base = ENV.fetch("XDG_CONFIG_HOME", File.join(Dir.home, ".config"))
      File.join(base, "textflow", "env")
    end

    def self.state_dir
      base = ENV.fetch("XDG_STATE_HOME", File.join(Dir.home, ".local", "state"))
      File.join(base, "textflow")
    end

    def self.ensure_file(path = nil, force: false)
      path ||= default_path
      FileUtils.mkdir_p(File.dirname(path))
      return path if File.exist?(path) && !force

      File.write(path, DEFAULT.to_yaml)
      path
    end

    def self.load(path = nil)
      path ||= default_path
      ensure_file(path)
      load_env_file
      raw = YAML.safe_load_file(path, aliases: false) || {}
      new(deep_merge(DEFAULT, stringify_keys(raw)), path)
    end

    def self.load_env_file(path = env_path)
      return unless File.exist?(path)

      File.foreach(path) do |line|
        stripped = line.strip
        next if stripped.empty? || stripped.start_with?("#")

        key, value = stripped.split("=", 2)
        next if key.nil? || value.nil? || key.empty?
        next if ENV.key?(key)

        ENV[key] = unquote_env(value.strip)
      end
    end

    def initialize(data, path)
      @data = data
      @path = path
    end

    def fetch(section, key)
      data.fetch(section).fetch(key)
    end

    def section(name)
      data.fetch(name)
    end

    def api_key_env
      fetch("ai", "api_key_env")
    end

    def api_key
      ENV[api_key_env]
    end

    def state_path(name)
      FileUtils.mkdir_p(self.class.state_dir)
      File.join(self.class.state_dir, name)
    end

    def self.deep_merge(defaults, overrides)
      defaults.merge(overrides) do |_key, old_value, new_value|
        if old_value.is_a?(Hash) && new_value.is_a?(Hash)
          deep_merge(old_value, new_value)
        else
          new_value
        end
      end
    end

    def self.stringify_keys(value)
      case value
      when Hash
        value.each_with_object({}) { |(key, item), result| result[key.to_s] = stringify_keys(item) }
      when Array
        value.map { |item| stringify_keys(item) }
      else
        value
      end
    end

    def self.unquote_env(value)
      if (value.start_with?('"') && value.end_with?('"')) ||
         (value.start_with?("'") && value.end_with?("'"))
        value[1...-1]
      else
        value
      end
    end
  end
end
