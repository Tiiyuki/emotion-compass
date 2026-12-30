# Loaded only by the CI comparison. Keep each example's size, options and actions.
require_relative "../../spec/rails_helper"

module BrowserDisplay
  def driven_by(driver, **options, &block)
    if driver == :selenium && options[:using] == :headless_chrome && ENV["BROWSER_DISPLAY"] == "xvfb"
      options[:using] = :chrome
      @xvfb_size = options[:screen_size]
    end
    super(driver, **options, &block).tap do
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

  config.after(:each, type: :system) do |example|
    next unless example.file_path.end_with?("password_changes_spec.rb", "dialog_flow_spec.rb",
      "consultation_history_spec.rb", "withdrawal_spec.rb", "questions_spec.rb")

    browser = page.driver.browser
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
