# frozen_string_literal: true

require "time"

require_relative "test_helper"
require "textflow/config"
require "textflow/status"

module TextFlow
  class StatusTest < Minitest::Test
    def test_stale_busy_status_reads_as_idle
      Dir.mktmpdir do |dir|
        with_env("XDG_STATE_HOME" => dir) do
          config = Config.new(Config::DEFAULT, nil)
          path = config.state_path("status.yml")
          File.write(
            path,
            {
              "activity" => "translate",
              "message" => "Translating ...",
              "updated_at" => (Time.now.utc - 601).iso8601
            }.to_yaml
          )

          assert_equal(
            { "activity" => "idle", "message" => "Ready" },
            Status.read(config)
          )
        end
      end
    end

    private

    def with_env(values)
      previous = values.to_h { |key, _value| [key, ENV[key]] }
      values.each { |key, value| ENV[key] = value }
      yield
    ensure
      previous.each do |key, value|
        value.nil? ? ENV.delete(key) : ENV[key] = value
      end
    end
  end
end
