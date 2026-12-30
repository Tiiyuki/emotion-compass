require "rails_helper"

RSpec.describe "Password change", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: screen_size do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
    @screenshot_dir = Rails.root.join("tmp/screenshots/visual_checks")
    FileUtils.mkdir_p(@screenshot_dir)
  end

  { desktop: [ 1280, 900 ], mobile: [ 390, 844 ] }.each do |device, size|
    context "on #{device}" do
      let(:screen_size) { size }

      it "changes the password and verifies both credentials" do
        user = open_password_change_form
        expect(page).to have_field("新しいパスワード")
        expect(page).to have_field("新しいパスワード（確認）")
        expect(page).to have_link("アカウント設定へ戻る", href: account_settings_path)
        capture("a08_form", device)

        fill_in "現在のパスワード", with: "Test1234"
        fill_in "新しいパスワード", with: "Newpass123"
        fill_in "新しいパスワード（確認）", with: "Newpass123"
        click_button "変更する"
        expect(page).to have_current_path(account_settings_path)
        expect(page).to have_content("パスワードを変更しました。")
        capture("a08_success", device)
        click_button "ログアウト"
        expect(page).to have_current_path(root_path)
        expect(page).to have_content("ログアウトしました。")
        click_link "ログイン", exact: true
        expect(page).to have_current_path(new_user_session_path)
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: "Test1234"
        click_button "ログイン"
        expect(page).to have_content("メールアドレスまたはパスワードが正しくありません。")
        capture("a08_old_password_rejected", device)

        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: "Newpass123"
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        expect(page).to have_content("ログインしました。")
        capture("a08_new_password_accepted", device)
      end

      it "shows validation errors and preserves the old password" do
        user = open_password_change_form
        if ENV["CHROME_PASSWORD_UI"]
          page.execute_script(<<~JS)
            window.updateEvents = {}
            window.updateObserver = new AbortController()
            for (const type of ["beforeinput", "input", "click", "submit", "turbo:submit-start"]) {
              document.addEventListener(type, () => {
                window.updateEvents[type] = (window.updateEvents[type] || 0) + 1
              }, { capture: true, passive: true, signal: window.updateObserver.signal })
            }
          JS
        end
        fill_in "現在のパスワード", with: "wrong"
        fill_in "新しいパスワード", with: "short"
        fill_in "新しいパスワード（確認）", with: "mismatch"
        click_button "変更する"
        if ENV["CHROME_PASSWORD_UI"]
          page.execute_script("window.updateObserver?.abort()")
          warn "A08 update events/focus=#{page.evaluate_script('[window.updateEvents, document.hasFocus()]').inspect}"
        end
        expect(page).to have_content("現在のパスワードが正しくありません。")
        expect(page).to have_content("パスワードは6文字以上で入力してください。")
        capture("a08_error", device)
        page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
        capture("a08_error_bottom", device)
        expect(user.reload.valid_password?("Test1234")).to be(true)
      end
    end
  end

  def open_password_change_form
    browser = page.driver.browser
    browser.manage.window.resize_to(*screen_size)
    if ENV["CI"]
      caps = browser.capabilities
      driver = caps["chrome"]&.dig("chromedriverVersion")&.split&.first
      warn "A08: Chrome=#{caps.browser_version} ChromeDriver=#{driver} width=#{screen_size.first}"
    end

    user = create(:user)
    visit new_user_session_path
    fill_in "メールアドレス", with: user.email
    fill_in "パスワード", with: "Test1234"
    click_button "ログイン"
    expect(page).to have_current_path(dashboard_path)
    click_link "アカウント設定"
    expect(page).to have_current_path(account_settings_path)
    observing = ENV["BROWSER_SESSION"]
    if observing
      page.execute_script(<<~JS)
        const section = document.querySelector("section[aria-labelledby=password-settings-heading]")
        window.passwordEvents = []
        for (const type of ["pointerdown", "pointerup", "click", "submit"]) {
          section?.addEventListener(type, event => window.passwordEvents.push(event.type), true)
        }
      JS
    end
    within("section[aria-labelledby=password-settings-heading]") { click_button "変更" }
    expect(page).to have_current_path(edit_password_change_path)
    expect(page).to have_field("現在のパスワード")
    user
  ensure
    warn "A08 change events=#{page.evaluate_script('window.passwordEvents').inspect}" if observing
  end

  def capture(name, device)
    width = page.evaluate_script("window.innerWidth")
    expect(width).to eq(screen_size.first)
    page.execute_script("window.scrollTo(0, 0)") unless name.end_with?("bottom")
    run_id = ENV.fetch("VISUAL_CHECK_RUN", "local")
    page.save_screenshot(@screenshot_dir.join("#{run_id}_#{name}_#{device}.png").to_s)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth")).to be(true)
  end
end
