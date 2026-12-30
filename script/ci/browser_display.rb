# Loaded only by the CI comparison. Keep each example's size, options and actions.
require_relative "../../spec/rails_helper"

module BrowserDisplay
  def driven_by(driver, **options, &block)
    if driver == :selenium && options[:using] == :headless_chrome && ENV["BROWSER_DISPLAY"] == "xvfb"
      options[:using] = :chrome
    end
    super(driver, **options, &block)
  end
end

RSpec.configure do |config|
  config.prepend BrowserDisplay, type: :system

  config.after(:each, type: :system) do |example|
    next unless example.file_path.end_with?("password_changes_spec.rb", "dialog_flow_spec.rb")

    browser = page.driver.browser
    caps = browser.capabilities
    driver = caps["chrome"]&.dig("chromedriverVersion")&.split&.first
    dimensions = page.evaluate_script("[innerWidth, innerHeight, screen.width, screen.height, document.hasFocus()]")
    warn "#{example.id} display=#{ENV.fetch('BROWSER_DISPLAY')} Chrome=#{caps.browser_version} " \
         "ChromeDriver=#{driver} viewport/screen/focus=#{dimensions.inspect}"
  end
end
