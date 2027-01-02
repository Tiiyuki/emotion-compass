RSpec.describe "Deployed app registration write checks" do
  before(:context) do
    skip "Production writes need the dedicated flag and an interactive terminal" unless ProductionChecks.write_tests_allowed?
    ProductionChecks.authorize_writes!
    ProductionChecks.wait_until_ready!
  end

  before do
    @session = ProductionChecks.new_session
    @email = ProductionChecks.new_account_email
  end

  after do
    if ProductionChecks.cleanup_required?(email: @email, submission_attempted: @submitted)
      ProductionChecks.delete_account!(@session, @email, @password)
    end
  ensure
    @session&.driver&.quit
  end

  def register(password)
    @password = password
    ProductionChecks.visit_page(@session, "/users/sign_up")
    form = ProductionChecks.form!(@session, "/users/sign_up", "/users")
    form.fill_in("user_email", with: @email)
    form.fill_in("user_password", with: password)
    form.fill_in("user_password_confirmation", with: password)
    @submitted = true
    form.click_button("新規登録")
  end

  it "registers a unique test account and automatically signs it in" do
    register(SecureRandom.base64(24))
    ProductionChecks.wait_for_path!(@session, "/dashboard")
    @session.find("[role='status']", exact_text: "アカウント登録が完了しました。")
    ProductionChecks.verify_identity!(@session, @email)
  end

  it "rejects invalid registration data without creating a test account" do
    register(SecureRandom.hex(2))
    @session.find("#error_explanation li", exact_text: "パスワードは6文字以上で入力してください。",
      wait: ProductionChecks::NAVIGATION_WAIT_SECONDS)
    ProductionChecks.wait_for_path!(@session, "/users/sign_up")
    unless ProductionChecks.sign_in_test_account!(@session, @email, @password) == false
      raise "Invalid registration sign-in rejection not confirmed"
    end

    @submitted = false
  end
end
