require "capybara"
require "capybara/rspec"
require "net/http"
require "nokogiri"
require "securerandom"
require "selenium-webdriver"
require "uri"

module ProductionChecks
  ALLOWED_HOST = "emotion-compass-gu1r.onrender.com"
  MAX_HEALTH_ATTEMPTS = 4
  NAVIGATION_WAIT_SECONDS = 15

  class AccountCleanupError < StandardError; end
  class RetryableHealthResponse < StandardError; end
  class NavigationError < StandardError; end

  def self.base_url
    @base_url ||= begin
      value = ENV.fetch("PRODUCTION_BASE_URL") do
        raise ArgumentError, "PRODUCTION_BASE_URL must be set to the deployed app's HTTPS origin"
      end
      validate_base_url(value)
    end
  end

  def self.validate_base_url(value)
    uri = URI.parse(value)
    valid_origin = uri.is_a?(URI::HTTPS) && uri.host&.casecmp?(ALLOWED_HOST) && uri.port == 443 &&
      uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil? && (uri.path.empty? || uri.path == "/")
    raise ArgumentError, "PRODUCTION_BASE_URL must be the allowed HTTPS origin https://#{ALLOWED_HOST}" unless valid_origin

    "https://#{ALLOWED_HOST}"
  rescue URI::InvalidURIError
    raise ArgumentError, "PRODUCTION_BASE_URL is invalid", cause: nil
  end

  def self.url(path)
    valid_path = path.start_with?("/") && !path.start_with?("//") && path.match?(%r{\A/[a-z_/]*\z})
    raise ArgumentError, "path must be a local path without query or fragment" unless valid_path

    "#{base_url}#{path}"
  end

  def self.get(path)
    attempt = 0

    begin
      uri = URI(url(path))
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 20) do |http|
        http.get(uri.request_uri)
      end
      raise RetryableHealthResponse, "health endpoint returned HTTP #{response.code}" if response.code.to_i >= 500

      response
    rescue Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, Errno::ECONNRESET, RetryableHealthResponse => error
      attempt += 1
      raise error if attempt >= MAX_HEALTH_ATTEMPTS

      sleep [ 2**(attempt - 1), 8 ].min
      retry
    end
  end

  def self.parse_html(response)
    Nokogiri::HTML(response.body, nil, response.type_params.fetch("charset"))
  end

  def self.wait_until_ready!
    response = get("/up")
    return response if response.code == "200"

    raise RetryableHealthResponse, "health endpoint returned HTTP #{response.code}"
  end

  def self.assert_allowed_navigation!(value)
    uri = URI.parse(value)
    allowed = uri.is_a?(URI::HTTPS) && uri.host&.casecmp?(ALLOWED_HOST) && uri.port == 443 && uri.userinfo.nil?
    raise ArgumentError, "browser navigation left the allowed host" unless allowed

    uri
  rescue URI::InvalidURIError
    raise ArgumentError, "browser navigation URL is invalid", cause: nil
  end

  def self.visit_page(session, path)
    session.visit(url(path))
    assert_allowed_navigation!(session.current_url)
    session
  end

  def self.wait_for_field!(session, locator)
    session.find_field(locator, wait: NAVIGATION_WAIT_SECONDS)
  rescue Capybara::ElementNotFound => error
    raise NavigationError, "field #{locator} did not appear; #{diagnostic(session)} (#{error.class})"
  end

  def self.diagnostic(session)
    assert_allowed_navigation!(session.current_url)
    alert_present = session.has_css?("[role='alert']", wait: 0)
    "alert_present=#{alert_present}, HTTP status unavailable from Selenium"
  rescue StandardError => error
    "page diagnostics unavailable (#{error.class})"
  end

  def self.wait_for_path!(session, expected_path)
    matched = session.has_current_path?(expected_path, wait: NAVIGATION_WAIT_SECONDS)
    current_uri = assert_allowed_navigation!(session.current_url)
    return current_uri if matched

    raise NavigationError,
          "expected path #{expected_path}; #{diagnostic(session)}"
  end

  def self.wait_for_path_change_or_alert!(session, from_path)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + NAVIGATION_WAIT_SECONDS

    loop do
      current_uri = assert_allowed_navigation!(session.current_url)
      return current_uri if current_uri.path != from_path || session.has_css?("[role='alert']", wait: 0)
      raise NavigationError, "submission stayed on #{from_path} without an alert; #{diagnostic(session)}" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 0.1
    end
  end

  def self.new_session
    require_approval!
    Capybara.register_driver(:production_chrome) do |app|
      options = Selenium::WebDriver::Chrome::Options.new
      options.binary = ENV.fetch("CHROME_BIN", "/usr/bin/chromium")
      options.add_argument("--headless")
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
      options.add_argument("--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE #{ALLOWED_HOST}")

      Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
    end

    Capybara::Session.new(:production_chrome, nil)
  end

  def self.write_tests_allowed?
    ENV["ALLOW_PRODUCTION_WRITE_TESTS"] == "YES" && !ENV.key?("CI") && $stdin.tty?
  end

  def self.authorize_writes!
    @authorized = false
    @generated_email = nil
    raise "Interactive authorization required" unless write_tests_allowed?

    print "登録と退会を #{base_url} で実行する場合のみ、対象ホスト名を入力してください > "
    raise "Not approved" unless $stdin.gets&.chomp == ALLOWED_HOST

    @authorized = true
  end

  def self.require_approval!
    raise "Production write not authorized" unless @authorized && write_tests_allowed?
  end

  def self.new_account_email
    require_approval!
    identifier = SecureRandom.uuid
    warn "Temporary QA reference prefix: #{identifier[0, 8]}"
    @generated_email = "qa-smoke-#{identifier}@example.com".freeze
  end

  def self.assert_target!(email)
    require_approval!
    raise "Not this run's generated account" unless email && email == @generated_email
  end

  def self.form!(session, path, action)
    require_approval!
    wait_for_path!(session, path)
    form = session.find("form[method='post'][action='#{action}']", wait: NAVIGATION_WAIT_SECONDS)
    target = URI.join(session.current_url, form[:action])
    raise NavigationError, "Unexpected form action" unless assert_allowed_navigation!(target.to_s).request_uri == action

    form
  end

  def self.verify_identity!(session, email)
    assert_target!(email)
    visit_page(session, "/email_change/edit")
    wait_for_path!(session, "/email_change/edit")
    displayed = session.find("main.auth-main > p", wait: NAVIGATION_WAIT_SECONDS).text.split.last
    raise AccountCleanupError, "Account mismatch" unless displayed == email
  end

  def self.delete_account!(session, email, password)
    verify_identity!(session, email)
    visit_page(session, "/account_settings/withdrawal")
    form = form!(session, "/account_settings/withdrawal", "/users")
    form.find("input[name='_method'][value='delete']", visible: :all)
    form.fill_in("current_password", with: password)
    form.check("confirm")
    form.click_button("アカウントを削除して退会する")
    wait_for_path!(session, "/")
    session.find("[role='status']", exact_text: "退会しました。", wait: NAVIGATION_WAIT_SECONDS)
    unless sign_in_test_account!(session, email, password) == false
      raise AccountCleanupError, "Sign-in rejection not confirmed"
    end

    @generated_email = nil
  rescue StandardError => error
    raise AccountCleanupError, "Deletion unverified (#{error.class}). Stop and review manually.", cause: nil
  end

  def self.sign_in_test_account!(session, email, password)
    assert_target!(email)
    visit_page(session, "/users/sign_in")
    form = form!(session, "/users/sign_in", "/users/sign_in")
    form.fill_in("user_email", with: email)
    form.fill_in("user_password", with: password)
    form.click_button("ログイン")
    uri = wait_for_path_change_or_alert!(session, "/users/sign_in")
    if uri.path == "/users/sign_in"
      alert = session.find("[role='alert']", wait: NAVIGATION_WAIT_SECONDS)
      return false if invalid_credentials_message?(alert.text.strip)

      raise NavigationError, "Unexpected sign-in error"
    end

    wait_for_path!(session, "/dashboard")
    verify_identity!(session, email)
    true
  end

  def self.invalid_credentials_message?(text)
    text == "メールアドレスまたはパスワードが正しくありません。"
  end

  def self.cleanup_required?(email:, submission_attempted:)
    !email.nil? && submission_attempted
  end
end
