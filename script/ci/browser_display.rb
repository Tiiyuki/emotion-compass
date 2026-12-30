# Loaded explicitly by the RSpec CI step, never by the application.
require_relative "../../spec/rails_helper"

module BrowserDisplay
  def driven_by(driver, **options, &block)
    return super unless Rails.env.test? && driver == :selenium && options[:using] == :headless_chrome

    super(driver, **options) do |chrome|
      block&.call(chrome)
      # Only change ChromeDriver's temporary profile, never a supplied profile.
      next if chrome.args.any? { |arg| arg.start_with?("--user-data-dir") }

      chrome.add_preference("credentials_enable_service", false)
      chrome.add_preference("credentials_enable_autosignin", false)
      chrome.add_preference("profile.password_manager_leak_detection", false)
    end
  end
end

RSpec.configure do |config|
  config.prepend BrowserDisplay, type: :system
end
