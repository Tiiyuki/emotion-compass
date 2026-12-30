# frozen_string_literal: true

# Diagnostic only: exercise the same browser input APIs without Rails, Turbo,
# a database, or any real user data. Do not use this as a replacement for RSpec.
require "base64"
require "capybara"
require "selenium-webdriver"
require "json"

Capybara.register_driver(:ci_textarea_probe) do |app|
  options = Selenium::WebDriver::Chrome::Options.new
  options.binary = ENV.fetch("CHROME_BIN")
  options.add_argument("--headless")
  options.add_argument("--no-sandbox")
  options.add_argument("--disable-dev-shm-usage")
  options.add_argument("--window-size=390,844")
  service = Selenium::WebDriver::Chrome::Service.new(path: ENV.fetch("SE_CHROMEDRIVER"))
  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options, service: service)
end

session = Capybara::Session.new(:ci_textarea_probe)
cases = [
  [ "fill_in ASCII", "Hello123", :fill_in ],
  [ "fill_in Japanese", "仕事が心配", :fill_in ],
  [ "send_keys ASCII", "Hello123", :send_keys ],
  [ "send_keys Japanese", "仕事が心配", :send_keys ]
].freeze

success = true
begin
  caps = session.driver.browser.capabilities
  driver_version = caps["chrome"]&.dig("chromedriverVersion")&.split&.first
  puts JSON.generate(probe: "versions", chrome: caps.browser_version, chromedriver: driver_version)
  cases.each_with_index do |(name, input, method), index|
    # Unique document per case prevents earlier focus or value state from leaking.
    html = <<~HTML
      <!doctype html>
      <html lang="ja"><meta charset="utf-8">
      <title>Input probe #{index}</title>
      <form action="about:blank" target="result">
        <label for="probe">Probe</label>
        <textarea id="probe" name="probe" rows="3" required></textarea>
        <input type="submit" value="送信する">
      </form>
      <iframe name="result" hidden></iframe>
      <script>
        const field = document.querySelector("#probe");
        const submission = [];
        for (const type of ["pointerdown", "pointerup", "click", "invalid", "submit", "formdata"]) {
          document.addEventListener(type, event => {
            if (event.target !== field) submission.push(type);
          }, true);
        }
        window.submission = submission;
        const names = ["keydown", "keyup", "beforeinput", "input", "compositionstart", "compositionend"];
        const counts = Object.fromEntries(names.map(name => [name, 0]));
        const trusted = Object.fromEntries(names.map(name => [name, 0]));
        for (const name of names) {
          field.addEventListener(name, event => {
            counts[name]++;
            if (event.isTrusted) trusted[name]++;
          });
        }
        window.probeState = () => ({
          counts, trusted, length: field.value.length,
          focused: document.activeElement === field,
          charset: document.characterSet,
          language: navigator.language
        });
      </script></html>
    HTML
    result = { probe: name, expected_length: input.length }
    begin
      session.visit("data:text/html;charset=utf-8;base64,#{Base64.strict_encode64(html)}")
      field = session.find_field("Probe")
      raise "probe field was not empty" unless field.value.empty?

      if method == :fill_in
        session.fill_in("Probe", with: input)
      else
        field.native.send_keys(input)
      end
      result[:matches] = session.find_field("Probe").value == input
      result[:state] = session.evaluate_script("window.probeState()")
      session.click_button("送信する")
      result[:submission] = session.evaluate_script("window.submission")
    rescue StandardError => e
      # Error class only, to avoid logging driver internals or environment details.
      result[:error_class] = e.class.name
    end
    puts JSON.generate(result)
    success = false unless result[:matches] && result[:state] && result[:submission]&.include?("formdata")
  end
rescue Selenium::WebDriver::Error::WebDriverError, KeyError => e
  puts JSON.generate(probe: "startup", error_class: e.class.name)
  success = false
ensure
  session.quit
end

exit 1 unless success
