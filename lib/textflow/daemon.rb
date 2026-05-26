# frozen_string_literal: true

require_relative "app_indicator"

module TextFlow
  class Daemon
    def initialize(config)
      @config = config
    end

    def run
      AppIndicator.new(@config).run
    end
  end
end
