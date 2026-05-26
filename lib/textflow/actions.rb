# frozen_string_literal: true

require_relative "clipboard"
require_relative "config"
require_relative "log"
require_relative "llm"
require_relative "speech"
require_relative "status"

module TextFlow
  class Actions
    def initialize(config)
      @config = config
      @clipboard = Clipboard.new(config)
      @llm = LLM.new(config)
      @speech = Speech.new(config, @llm, @clipboard)
    end

    def translate_selection
      translate_clipboard
    end

    def translate_clipboard
      Status.busy(@config, "translate", "Translating ...") do
        with_action_lock do
          input = @clipboard.read_text
          if input.strip.empty?
            Log.info("Clipboard is empty; nothing to translate.")
            return
          end

          Log.info("Translating clipboard #{Log.describe_text(input)}")
          Log.content("Input", input)
          output = @llm.translate(input)
          Log.content("Output", output)
          Log.info("Writing translated text to clipboard")
          @clipboard.write_text(output)
          Log.info("Done")
        end
      end
    end

    def fix_selection
      fix_clipboard
    end

    def fix_clipboard
      Status.busy(@config, "repair", "Rewriting ...") do
        with_action_lock do
          input = @clipboard.read_text
          if input.strip.empty?
            Log.info("Clipboard is empty; nothing to fix.")
            return
          end

          Log.info("Rewriting clipboard #{Log.describe_text(input)}")
          Log.content("Input", input)
          output = @llm.fix_text(input)
          Log.content("Output", output)
          Log.info("Writing rewritten text to clipboard")
          @clipboard.write_text(output)
          Log.info("Done")
        end
      end
    end

    def dictate_toggle
      with_action_lock do
        @speech.toggle
      end
    end

    private

    def with_action_lock
      File.open(@config.state_path("action.lock"), File::RDWR | File::CREAT, 0o600) do |lock|
        unless lock.flock(File::LOCK_EX | File::LOCK_NB)
          Log.info("Another action is still running.")
          return
        end

        yield
      rescue StandardError => e
        Log.info("Error: #{e.message}")
        warn("#{e.class}: #{e.message}")
        warn(e.backtrace.join("\n")) if ENV["TEXTFLOW_DEBUG"] == "1"
        raise
      ensure
        lock.flock(File::LOCK_UN) unless lock.closed?
      end
    end
  end
end
