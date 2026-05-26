# frozen_string_literal: true

require "fileutils"
require "time"

module TextFlow
  module Log
    @enabled = ENV["TEXTFLOW_LOGS"] == "1"
    @content_enabled = false
    @file_path = nil

    module_function

    def enable!
      @enabled = true
    end

    def disable!
      @enabled = false
    end

    def enable_content!
      @content_enabled = true
    end

    def disable_content!
      @content_enabled = false
    end

    def enable_file!(path)
      @file_path = path
      FileUtils.mkdir_p(File.dirname(path))
    end

    def info(message)
      write(message)
    end

    def content(label, text)
      unless @content_enabled
        write("#{label}: [#{text.to_s.bytesize} bytes, hidden without --debug]")
        return
      end

      write("#{label}:\n#{text}")
    end

    def describe_text(text)
      detail = "#{text.to_s.bytesize} bytes"
      return detail unless @content_enabled

      "#{detail}, preview #{quote(text)}"
    end

    def debug?
      @content_enabled
    end

    def write(message)
      return unless @enabled || @file_path

      if @enabled
        puts(message)
        $stdout.flush
      end
      append_file(message) if @file_path
    end

    def quote(text, max_length: 90)
      compact = text.to_s.gsub(/\s+/, " ").strip
      compact = "#{compact[0, max_length - 1]}..." if compact.length > max_length
      compact.inspect
    end

    def append_file(message)
      File.open(@file_path, "a") do |file|
        file.puts("[#{Time.now.iso8601}] #{message}")
      end
    end
  end
end
