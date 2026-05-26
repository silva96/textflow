# frozen_string_literal: true

require "fileutils"
require "time"
require "yaml"

module TextFlow
  module Status
    IDLE = "idle"
    STALE_BUSY_SECONDS = 10 * 60

    module_function

    def idle(config, message = "Ready")
      update(config, IDLE, message)
    end

    def busy(config, activity, message)
      update(config, activity, message)
      yield
    ensure
      idle(config)
    end

    def update(config, activity, message)
      path = config.state_path("status.yml")
      tmp_path = "#{path}.#{$$}.tmp"
      payload = {
        "activity" => activity.to_s,
        "message" => message.to_s,
        "updated_at" => Time.now.utc.iso8601
      }

      FileUtils.mkdir_p(File.dirname(path))
      File.write(tmp_path, payload.to_yaml)
      File.rename(tmp_path, path)
    ensure
      FileUtils.rm_f(tmp_path) if tmp_path && File.exist?(tmp_path)
    end

    def read(config)
      path = config.state_path("status.yml")
      return { "activity" => IDLE, "message" => "Ready" } unless File.exist?(path)

      data = YAML.safe_load_file(path, aliases: false)
      return { "activity" => IDLE, "message" => "Ready" } unless data.is_a?(Hash)

      activity = data.fetch("activity", IDLE).to_s
      return { "activity" => IDLE, "message" => "Ready" } if stale_busy?(activity, data["updated_at"])

      {
        "activity" => activity,
        "message" => data.fetch("message", "Ready").to_s
      }
    rescue Psych::Exception, Errno::ENOENT
      { "activity" => IDLE, "message" => "Ready" }
    end

    def stale_busy?(activity, updated_at)
      return false if activity == IDLE || updated_at.to_s.empty?

      Time.now.utc - Time.parse(updated_at.to_s) > STALE_BUSY_SECONDS
    rescue ArgumentError
      false
    end
  end
end
