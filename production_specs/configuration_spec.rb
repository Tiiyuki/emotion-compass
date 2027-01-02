RSpec.describe ProductionChecks do
  before do
    # Neither HTTP nor a real browser is allowed in these offline examples.
    allow(ProductionChecks).to receive(:warn)
    expect(Net::HTTP).not_to receive(:new)
    expect(TCPSocket).not_to receive(:open)
    expect(TCPSocket).not_to receive(:new)
    expect(Socket).not_to receive(:tcp)
    expect(Capybara::Session).not_to receive(:new)
    expect(Selenium::WebDriver).not_to receive(:for)
    allow(Net::HTTP).to receive(:start).and_raise("Unexpected HTTP request")
  end

  it "decodes binary HTML using the HTTP charset without a meta charset" do
    response = Net::HTTPOK.new("1.1", "200", "OK")
    response["Content-Type"] = "text/html; charset=utf-8"
    allow(response).to receive(:body).and_return("<html><body><h1>新規登録</h1></body></html>".b)

    expect(ProductionChecks.parse_html(response).at_css("h1").text).to eq("新規登録")
  end

  it "refuses a missing write flag before any interaction or browser setup" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ALLOW_PRODUCTION_WRITE_TESTS").and_return(nil)
    expect($stdin).not_to receive(:gets)
    expect { ProductionChecks.authorize_writes! }.to raise_error(RuntimeError, /authorization required/)
    expect { ProductionChecks.new_session }.to raise_error(RuntimeError, /not authorized/)
  end

  it "requires the exact typed host even with the write flag" do
    allow(ProductionChecks).to receive(:write_tests_allowed?).and_return(true)
    allow(ProductionChecks).to receive(:base_url).and_return("https://emotion-compass-gu1r.onrender.com")
    allow(ProductionChecks).to receive(:print)
    allow($stdin).to receive(:gets).and_return("example.com\n")
    expect { ProductionChecks.authorize_writes! }.to raise_error(RuntimeError, "Not approved")
    expect { ProductionChecks.new_session }.to raise_error(RuntimeError, /not authorized/)
  end

  it "does not echo malformed URL credentials or diagnostic paths" do
    marker = "dummy-sensitive-marker"
    expect { ProductionChecks.validate_base_url("https://bad host/#{marker}") }.to raise_error(ArgumentError) do |error|
      expect(error.full_message).not_to include(marker)
    end
    session = double(:session, current_url: "https://emotion-compass-gu1r.onrender.com/#{marker}", has_css?: false)
    expect(ProductionChecks.diagnostic(session)).not_to include(marker)
  end

  it "logs only a short reference without the generated address" do
    allow(ProductionChecks).to receive(:require_approval!)
    allow(SecureRandom).to receive(:uuid).and_return("12345678-private-marker")
    expect(ProductionChecks).to receive(:warn).with("Temporary QA reference prefix: 12345678").once
    ProductionChecks.new_account_email
  end

  it "accepts only the deployed app HTTPS origin" do
    expect(ProductionChecks.validate_base_url("https://emotion-compass-gu1r.onrender.com"))
      .to eq("https://emotion-compass-gu1r.onrender.com")
  end

  it "rejects a different host, non-HTTPS origin, or extra URL components" do
    [
      "https://example.com",
      "http://emotion-compass-gu1r.onrender.com",
      "https://emotion-compass-gu1r.onrender.com:8443",
      "https://emotion-compass-gu1r.onrender.com/path",
      "https://someone@emotion-compass-gu1r.onrender.com"
    ].each do |value|
      expect { ProductionChecks.validate_base_url(value) }.to raise_error(ArgumentError)
    end
  end

  it "rejects browser navigation away from the deployed host" do
    expect do
      ProductionChecks.assert_allowed_navigation!("https://example.com/")
    end.to raise_error(ArgumentError, "browser navigation left the allowed host")
  end

  it "rejects absolute or protocol-relative paths" do
    [ "https://example.com", "//example.com", "/users/sign_up?next=//example.com" ].each do |path|
      expect { ProductionChecks.url(path) }.to raise_error(ArgumentError)
    end
  end

  it "checks a failed sign-in alert before another navigation can consume it" do
    allow(ProductionChecks).to receive(:base_url).and_return("https://emotion-compass-gu1r.onrender.com")
    allow(ProductionChecks).to receive(:require_approval!)
    email = ProductionChecks.new_account_email
    path = "/users/sign_in"
    session = double(:session, current_url: ProductionChecks.url(path))
    expect(session).to receive(:visit).with(ProductionChecks.url(path)).once
    form = double(:form)
    allow(ProductionChecks).to receive(:form!).with(session, path, path).and_return(form)
    allow(form).to receive(:fill_in)
    expect(form).to receive(:click_button).with("ログイン")
    allow(session).to receive(:has_css?).with("[role='alert']", wait: 0).and_return(true)
    alert = double(:alert, text: "メールアドレスまたはパスワードが正しくありません。")
    allow(session).to receive(:find).with("[role='alert']", wait: 15).and_return(alert)
    expect(ProductionChecks.sign_in_test_account!(session, email, "local-fixture")).to be(false)
  end

  it "uses a bounded Capybara wait for the post-registration path" do
    allow(ProductionChecks).to receive(:base_url).and_return("https://emotion-compass-gu1r.onrender.com")
    session = double(:session)
    current_url = "https://emotion-compass-gu1r.onrender.com/dashboard"
    allow(session).to receive(:has_current_path?).with("/dashboard", wait: 15).and_return(true)
    allow(session).to receive(:current_url) { current_url }

    result = ProductionChecks.wait_for_path!(session, "/dashboard")

    expect(result.path).to eq("/dashboard")
    expect(session).to have_received(:has_current_path?).with("/dashboard", wait: 15)
  end

  it "recognizes the sign-in failure alert without navigating again" do
    allow(ProductionChecks).to receive(:base_url).and_return("https://emotion-compass-gu1r.onrender.com")
    session = double(:session)
    current_url = "https://emotion-compass-gu1r.onrender.com/users/sign_in"
    allow(session).to receive(:current_url) { current_url }
    allow(session).to receive(:has_css?).with("[role='alert']", wait: 0).and_return(true)

    result = ProductionChecks.wait_for_path_change_or_alert!(session, "/users/sign_in")

    expect(result.path).to eq("/users/sign_in")
  end

  context "after registration was submitted" do
    let(:session) { double(:session) }
    let(:email) { ProductionChecks.new_account_email }
    let(:notice) { { exact_text: "退会しました。", wait: 15 } }

    before do
      form = double(:form)
      allow(ProductionChecks).to receive(:require_approval!)
      expect(ProductionChecks).to receive(:verify_identity!).with(session, email).ordered
      expect(ProductionChecks).to receive(:visit_page).with(session, "/account_settings/withdrawal").ordered
      allow(ProductionChecks).to receive(:form!).and_return(form)
      expect(form).to receive(:find).with("input[name='_method'][value='delete']", visible: :all)
      expect(form).to receive(:fill_in).with("current_password", with: "local-fixture")
      expect(form).to receive(:check).with("confirm")
      expect(form).to receive(:click_button).with("アカウントを削除して退会する").ordered
      expect(ProductionChecks).to receive(:wait_for_path!).with(session, "/").ordered
    end

    it "stops if the withdrawal notice is missing without relying on a failed login" do
      expect(session).to receive(:find).with("[role='status']", **notice).and_raise(Capybara::ElementNotFound, "dummy-private")
      expect(ProductionChecks).not_to receive(:sign_in_test_account!)
      expect { ProductionChecks.delete_account!(session, email, "local-fixture") }
        .to raise_error(ProductionChecks::AccountCleanupError) do |error|
          expect(error.full_message).not_to include("dummy-private", email, "local-fixture")
          expect(error.cause).to be_nil
        end
    end

    [ true, nil ].each do |result|
      it "rejects unverified deletion after the notice when sign-in returns #{result.inspect}" do
        expect(session).to receive(:find).with("[role='status']", **notice).ordered
        expect(ProductionChecks).to receive(:sign_in_test_account!).ordered.and_return(result)
        expect { ProductionChecks.delete_account!(session, email, "local-fixture") }
          .to raise_error(ProductionChecks::AccountCleanupError, /Deletion unverified/)
      end
    end

    it "accepts deletion only after the notice and explicit rejection of the same credentials" do
      expect(session).to receive(:find).with("[role='status']", **notice).ordered
      expect(ProductionChecks).to receive(:sign_in_test_account!).with(session, email, "local-fixture").ordered.and_return(false)
      ProductionChecks.delete_account!(session, email, "local-fixture")
      expect { ProductionChecks.assert_target!(email) }.to raise_error(RuntimeError, /generated account/)
    end
  end

  it "stops before visiting the withdrawal form for an unrelated account" do
    allow(ProductionChecks).to receive(:require_approval!)
    ProductionChecks.new_account_email
    expect(ProductionChecks).not_to receive(:visit_page)
    expect do
      ProductionChecks.delete_account!(double(:session), "other@example.com", "local-fixture")
    end.to raise_error(ProductionChecks::AccountCleanupError)
  end

  it "rejects a signed-in identity mismatch before deletion" do
    allow(ProductionChecks).to receive(:require_approval!)
    email = ProductionChecks.new_account_email
    session = double(:session, find: double(:identity, text: "other@example.com"))
    expect(ProductionChecks).to receive(:visit_page).with(session, "/email_change/edit").once
    allow(ProductionChecks).to receive(:wait_for_path!)
    expect(ProductionChecks).not_to receive(:form!)
    expect do
      ProductionChecks.delete_account!(session, email, "local-fixture")
    end.to raise_error(ProductionChecks::AccountCleanupError)
  end

  it "blocks writes on CI even when the flag is set" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ALLOW_PRODUCTION_WRITE_TESTS").and_return("YES")
    allow(ENV).to receive(:key?).and_call_original
    allow(ENV).to receive(:key?).with("CI").and_return(true)
    expect(ProductionChecks.write_tests_allowed?).to be(false)
  end

  it "does not clean up an account when registration was never submitted" do
    expect(ProductionChecks.cleanup_required?(email: "qa-smoke-local@example.com", submission_attempted: false)).to be(false)
  end

  it "keeps cleanup enabled when registration submission may have reached the server" do
    expect(ProductionChecks.cleanup_required?(email: "qa-smoke-local@example.com", submission_attempted: true)).to be(true)
  end

  it "waits for delayed form fields with a bounded timeout" do
    session = double(:session)
    field = double(:field)
    allow(session).to receive(:find_field).with("user_email", wait: 15).and_return(field)

    expect(ProductionChecks.wait_for_field!(session, "user_email")).to eq(field)
  end

  it "retries the readiness check after a cold-start response" do
    allow(ProductionChecks).to receive(:base_url).and_return("https://emotion-compass-gu1r.onrender.com")
    ready_response = double(:response, code: "200")
    http = double(:http)
    expect(http).to receive(:get).with("/up").once.and_return(ready_response)
    attempts = 0
    expect(Net::HTTP).to receive(:start).with(ProductionChecks::ALLOWED_HOST, 443,
      use_ssl: true, open_timeout: 10, read_timeout: 20).twice do |*_args, &block|
      attempts += 1
      raise Net::ReadTimeout if attempts == 1

      block.call(http)
    end
    allow(ProductionChecks).to receive(:sleep)

    expect(ProductionChecks.wait_until_ready!).to eq(ready_response)
    expect(attempts).to eq(2)
  end

  it "does not treat an unrelated sign-in alert as proof of deletion" do
    expect(ProductionChecks.invalid_credentials_message?("Server error; try again later.")).to be(false)
    expect(ProductionChecks.invalid_credentials_message?("メールアドレスまたはパスワードが正しくありません。")).to be(true)
    expect(ProductionChecks.invalid_credentials_message?("Invalid Email or password.")).to be(false)
  end
end
