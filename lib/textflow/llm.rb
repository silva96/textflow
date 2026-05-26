# frozen_string_literal: true

require "ruby_llm"

module TextFlow
  class LLM
    def initialize(config)
      @config = config
      configure_ruby_llm
    end

    def translate(text)
      prompt = <<~PROMPT.strip
        Translate the user's text to #{@config.fetch("text", "target_language")}.
        Preserve meaning, formatting, line breaks, URLs, code, numbers, names, and placeholders.
        Return only the translated text without commentary.
      PROMPT

      complete(prompt, text)
    end

    def fix_text(text)
      prompt = <<~PROMPT.strip
        Rewrite the user's text so it sounds natural to a native speaker.
        Fix typos, grammar, punctuation, and awkward or non-native phrasing.
        Preserve meaning, tone, formatting, line breaks, URLs, code, numbers, names, and placeholders.
        Return only the fixed text without commentary.
      PROMPT

      complete(prompt, text)
    end

    def clean_transcript(text)
      prompt = <<~PROMPT.strip
        Clean this speech transcript.
        Remove filler words, false starts, stutters, repeated fragments, and obvious transcription artifacts.
        Add punctuation and paragraph breaks when useful.
        Preserve the speaker's meaning and language.
        Return only the cleaned text without commentary.
      PROMPT

      complete(prompt, text)
    end

    def transcribe(path)
      options = {
        model: @config.fetch("audio", "transcription_model"),
        prompt: "Return only a plain text transcript."
      }
      language = @config.fetch("audio", "language")
      options[:language] = language if language && !language.to_s.empty?

      response = RubyLLM.transcribe(path.to_s, **options)
      content_from(response, text_method: :text)
    rescue RubyLLM::Error => e
      raise "Transcription failed: #{e.message}"
    end

    private

    def complete(instructions, text)
      chat = RubyLLM.chat(model: @config.fetch("ai", "model"), provider: :openai)
      chat = chat.with_temperature(@config.fetch("ai", "temperature").to_f)
      chat.with_instructions(instructions)
      response = chat.ask(text)
      content_from(response)
    rescue RubyLLM::Error => e
      raise "LLM request failed: #{e.message}"
    end

    def configure_ruby_llm
      api_key = @config.api_key
      raise "Missing API key. Set #{@config.api_key_env} or add it to ~/.config/textflow/env." if api_key.to_s.empty?

      config = @config
      RubyLLM.configure do |ruby_llm|
        ruby_llm.openai_api_key = api_key
        ruby_llm.openai_api_base = config.fetch("ai", "openai_api_base") if config.fetch("ai", "openai_api_base")
        ruby_llm.default_model = config.fetch("ai", "model")
        ruby_llm.default_transcription_model = config.fetch("audio", "transcription_model")
        ruby_llm.request_timeout = config.fetch("ai", "timeout_seconds").to_i
      end
    end

    def content_from(response, text_method: :content)
      if response.respond_to?(text_method)
        response.public_send(text_method).to_s.strip
      elsif response.respond_to?(:content)
        response.content.to_s.strip
      else
        response.to_s.strip
      end
    end
  end
end

