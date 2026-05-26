# frozen_string_literal: true

require "stringio"

require_relative "test_helper"
require "textflow/log"

module TextFlow
  class LogTest < Minitest::Test
    def setup
      Log.disable_content!
      Log.enable!
    end

    def test_content_is_hidden_without_debug
      output = capture_stdout do
        Log.content("Input", "secret text")
      end

      assert_includes output, "Input: [11 bytes, hidden without --debug]"
      refute_includes output, "secret text"
    end

    def test_content_is_visible_when_debug_content_enabled
      Log.enable_content!

      output = capture_stdout do
        Log.content("Input", "secret text")
      end

      assert_includes output, "Input:\nsecret text"
    end

    private

    def capture_stdout
      previous = $stdout
      buffer = StringIO.new
      $stdout = buffer
      yield
      buffer.string
    ensure
      $stdout = previous
    end
  end
end
