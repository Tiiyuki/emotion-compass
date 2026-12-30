# Loaded only by the CI comparison. Keep each example's size, options and actions.
require_relative "../../spec/rails_helper"

module BrowserDisplay
  def driven_by(driver, **options, &block)
    if driver == :selenium && options[:using] == :headless_chrome && ENV["BROWSER_DISPLAY"] == "xvfb"
      options[:using] = :chrome
      @xvfb_size = options[:screen_size]
    end
    super(driver, **options) do |chrome|
      block&.call(chrome)
      # ChromeDriver creates a temporary profile for these test sessions.
      if Rails.env.test? && options[:using] == :headless_chrome && ENV["CHROME_PASSWORD_UI"] == "suppressed"
        chrome.add_preference("credentials_enable_service", false)
        chrome.add_preference("credentials_enable_autosignin", false)
        chrome.add_preference("profile.password_manager_leak_detection", false)
      end
    end.tap do
      @comparison_session = Capybara.current_session if driver == :selenium
      page.driver.browser.manage.window.resize_to(*@xvfb_size) if @xvfb_size
    end
  end

  # Some examples resize again after driven_by. Respect that final size.
  def visit(...)
    if @xvfb_size&.first == 390
      @xvfb_size = nil
      width, height, ratio = page.evaluate_script("[innerWidth, innerHeight, devicePixelRatio]")
      if width == 500 # Chrome's minimum normal window width
        warn "Xvfb viewport before CDP: #{width}x#{height} DPR=#{ratio}"
        @metrics_browser = page.driver.browser
        @metrics_browser.execute_cdp("Emulation.setDeviceMetricsOverride",
          width: 390, height: height, deviceScaleFactor: ratio, mobile: false)
      end
    end
    super
  end
end

RSpec.configure do |config|
  config.prepend BrowserDisplay, type: :system

  mode = ENV.fetch("BROWSER_SESSION", "reuse")
  raise "Unknown browser session mode" unless %w[reuse fresh].include?(mode)

  # Rails takes the failure screenshot and resets Capybara inside example.run.
  # Keep the original session because teardown may restore the default driver.
  config.around(:each, type: :system) do |example|
    if example.file_path.end_with?("password_changes_spec.rb")
      record = lambda do |event|
        data = event.payload
        warn "A08 #{event.name} #{data[:controller]}##{data[:action]} #{data[:status]}"
      end
      ActiveSupport::Notifications.subscribed(record, /\A(start_processing|process_action)\.action_controller\z/) { example.run }
    else
      example.run
    end
  ensure
    @comparison_session&.quit if mode == "fresh"
  end

  sessions = {}
  profiles = {}
  config.after(:each, type: :system) do |example|
    next unless @comparison_session

    browser = @comparison_session.driver.browser
    # ChromeDriver uses a temporary profile by default. Log only process-local ordinals.
    id = Selenium::WebDriver::DriverExtensions::HasSessionId.instance_method(:session_id).bind_call(browser)
    path = browser.capabilities["chrome"].fetch("userDataDir")
    raise "Missing Chrome session or profile" if id.blank? || path.blank?

    repeated = sessions.key?(id) || profiles.key?(path)
    session = sessions[id] ||= sessions.size + 1
    profile = profiles[path] ||= profiles.size + 1
    warn "#{example.id} mode=#{mode} session=#{session} profile=#{profile}"
    raise "Expected a new Chrome session and profile" if mode == "fresh" && repeated

    next unless example.file_path.end_with?("password_changes_spec.rb", "dialog_flow_spec.rb",
      "consultation_history_spec.rb", "withdrawal_spec.rb", "questions_spec.rb")

    caps = browser.capabilities
    driver = caps["chrome"]&.dig("chromedriverVersion")&.split&.first
    dimensions = page.evaluate_script(<<~JS)
      ({viewport: [innerWidth, innerHeight], outer: [outerWidth, outerHeight],
        screen: [screen.width, screen.height], dpr: devicePixelRatio, focus: document.hasFocus()})
    JS
    warn "#{example.id} display=#{ENV.fetch('BROWSER_DISPLAY')} Chrome=#{caps.browser_version} " \
         "ChromeDriver=#{driver} metrics=#{dimensions.inspect}"
  ensure
    @metrics_browser&.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
