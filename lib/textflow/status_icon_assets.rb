# frozen_string_literal: true

require "fileutils"

module TextFlow
  module StatusIconAssets
    ICON_VERSION = "v2"
    ICONS = {
      "idle" => ["#111827", "TextFlow ready"],
      "translate" => ["#2563eb", "Translating ..."],
      "repair" => ["#7c3aed", "Rewriting ..."],
      "dictate" => ["#059669", "Listening ..."]
    }.freeze

    module_function

    def activity?(activity)
      ICONS.key?(activity)
    end

    def label(activity, message = nil)
      return nil if activity == "idle"

      busy_label(message) || ICONS.fetch(activity).last
    end

    def fallback_message(activity)
      ICONS.fetch(activity).last
    end

    def icon_path(activity)
      File.join(icon_dir, "#{icon_name(activity)}.svg")
    end

    def icon_name(activity)
      "textflow-#{ICON_VERSION}-#{activity}"
    end

    def icon_dir
      base = ENV.fetch("XDG_CACHE_HOME", File.join(Dir.home, ".cache"))
      File.join(base, "textflow", "icons")
    end

    def write_icons
      FileUtils.mkdir_p(icon_dir)
      ICONS.each do |activity, (color, _message)|
        File.write(icon_path(activity), svg(color))
      end
    end

    def busy_label(message)
      text = message.to_s.strip
      return nil if text.empty?

      text.end_with?("...") ? text : "#{text} ..."
    end

    def svg(color)
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
          <rect x="4" y="4" width="56" height="56" rx="12" fill="#{color}"/>
          <path d="M18 22h28M18 32h20M18 42h28" fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>
          <path d="M42 18l8 8-8 8" fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>
        </svg>
      SVG
    end
  end
end
