# frozen_string_literal: true

require "ffi"
require "rbconfig"

require_relative "config"
require_relative "log"
require_relative "status"
require_relative "status_icon_assets"

module TextFlow
  module GLib
    extend FFI::Library

    ffi_lib ["glib-2.0", "libglib-2.0.so.0"]

    G_LOG_LEVEL_WARNING = 1 << 4

    attach_function :g_timeout_add, [:uint, :pointer, :pointer], :uint
    attach_function :g_log_set_handler, [:string, :int, :pointer, :pointer], :uint
  end

  module GObject
    extend FFI::Library

    ffi_lib ["gobject-2.0", "libgobject-2.0.so.0"]

    attach_function :g_signal_connect_data,
                    [:pointer, :string, :pointer, :pointer, :pointer, :int],
                    :ulong
  end

  module Gtk
    extend FFI::Library

    ffi_lib ["gtk-3", "libgtk-3.so.0"]

    attach_function :gtk_init_check, [:pointer, :pointer], :bool
    attach_function :gtk_main, [], :void
    attach_function :gtk_main_quit, [], :void
    attach_function :gtk_menu_new, [], :pointer
    attach_function :gtk_menu_item_new_with_label, [:string], :pointer
    attach_function :gtk_separator_menu_item_new, [], :pointer
    attach_function :gtk_menu_shell_append, [:pointer, :pointer], :void
    attach_function :gtk_widget_show_all, [:pointer], :void
  end

  module AyatanaAppIndicator
    extend FFI::Library

    ffi_lib [
      "ayatana-appindicator3",
      "libayatana-appindicator3.so.1"
    ]

    attach_function :app_indicator_new_with_path, [:string, :string, :int, :string], :pointer
    attach_function :app_indicator_set_status, [:pointer, :int], :void
    attach_function :app_indicator_set_icon, [:pointer, :string, :string], :void
    attach_function :app_indicator_set_label, [:pointer, :string, :string], :void
    attach_function :app_indicator_set_menu, [:pointer, :pointer], :void
    attach_function :app_indicator_set_title, [:pointer, :string], :void
  end

  class AppIndicator
    CATEGORY_APPLICATION_STATUS = 0
    STATUS_ACTIVE = 1

    def initialize(config)
      @config = config
      @last_activity = nil
      @last_message = nil
      @timeout_callback = nil
      @indicator = nil
      @menu = nil
      @signal_callbacks = []
      @log_suppressor = nil
    end

    def run
      Log.info("Starting AppIndicator backend: libayatana-appindicator3")
      suppress_deprecation_warning
      StatusIconAssets.write_icons
      Status.idle(@config)
      raise "Could not initialize GTK for the AppIndicator menu." unless Gtk.gtk_init_check(nil, nil)

      create_indicator
      install_signal_handlers
      Gtk.gtk_main
    end

    private

    def create_indicator
      @indicator = AyatanaAppIndicator.app_indicator_new_with_path(
        "textflow",
        StatusIconAssets.icon_name("idle"),
        CATEGORY_APPLICATION_STATUS,
        StatusIconAssets.icon_dir
      )
      raise "Could not create AppIndicator." if @indicator.null?

      @menu = Gtk.gtk_menu_new
      add_menu_item("Translate clipboard") { spawn_action("translate") }
      add_menu_item("Fix clipboard") { spawn_action("fix") }
      add_menu_item("Start/stop dictation") { spawn_action("dictate-toggle") }
      add_separator
      add_menu_item("Quit") { quit }
      Gtk.gtk_widget_show_all(@menu)

      AyatanaAppIndicator.app_indicator_set_title(@indicator, "TextFlow")
      AyatanaAppIndicator.app_indicator_set_menu(@indicator, @menu)
      AyatanaAppIndicator.app_indicator_set_status(@indicator, STATUS_ACTIVE)
      update_from_status
      Log.info("AppIndicator GTK menu registered")

      interval = (@config.fetch("status_icon", "poll_interval_seconds").to_f * 1000).to_i
      interval = 250 if interval <= 0
      @timeout_callback = FFI::Function.new(:bool, [:pointer]) do |_data|
        update_from_status
        true
      end
      GLib.g_timeout_add(interval, @timeout_callback, nil)
    end

    def update_from_status
      status = Status.read(@config)
      activity = StatusIconAssets.activity?(status["activity"]) ? status["activity"] : "idle"
      message = status["message"].to_s.empty? ? StatusIconAssets.fallback_message(activity) : status["message"]
      return if activity == @last_activity && message == @last_message

      AyatanaAppIndicator.app_indicator_set_icon(
        @indicator,
        StatusIconAssets.icon_name(activity),
        message
      )
      label = StatusIconAssets.label(activity, message)
      AyatanaAppIndicator.app_indicator_set_label(@indicator, label, label ? "Transcribing ..." : nil)
      @last_activity = activity
      @last_message = message
    end

    def add_menu_item(label, &block)
      item = Gtk.gtk_menu_item_new_with_label(label)
      callback = FFI::Function.new(:void, [:pointer, :pointer]) do |_widget, _data|
        block.call
      end
      @signal_callbacks << callback
      GObject.g_signal_connect_data(item, "activate", callback, nil, nil, 0)
      Gtk.gtk_menu_shell_append(@menu, item)
      Log.info("Registered menu item: #{label}")
    end

    def add_separator
      Gtk.gtk_menu_shell_append(@menu, Gtk.gtk_separator_menu_item_new)
    end

    def spawn_action(command)
      Process.spawn(*command_for(command), out: File::NULL, err: File::NULL)
    rescue SystemCallError => e
      warn("TextFlow: could not start #{command}: #{e.message}")
    end

    def command_for(command)
      root = File.expand_path("../..", __dir__)
      executable = File.join(root, "bin", "textflow")
      bundle = Gem.bin_path("bundler", "bundle")
      argv = [RbConfig.ruby, bundle, "exec", executable]
      argv.concat(["--config", @config.path]) if @config.path
      argv << command
      argv
    end

    def install_signal_handlers
      %w[INT TERM].each do |signal|
        Signal.trap(signal) { quit }
      end
    end

    def suppress_deprecation_warning
      @log_suppressor = FFI::Function.new(:void, [:string, :int, :string, :pointer]) do |domain, level, message, _data|
        next if domain == "libayatana-appindicator" &&
                (level & GLib::G_LOG_LEVEL_WARNING) != 0 &&
                message.include?("deprecated")

        warn("#{domain}: #{message}")
      end
      GLib.g_log_set_handler(
        "libayatana-appindicator",
        GLib::G_LOG_LEVEL_WARNING,
        @log_suppressor,
        nil
      )
    end

    def quit
      Gtk.gtk_main_quit
    end
  end
end
