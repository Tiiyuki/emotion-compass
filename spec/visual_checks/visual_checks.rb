require "rails_helper"
require "fileutils"
require "securerandom"

RSpec.describe "A02/A04/A05/A06 visual checks", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: screen_size do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
    @screenshot_dir = Rails.root.join("tmp/screenshots/visual_checks")
    FileUtils.mkdir_p(@screenshot_dir)
    @layout_issues = []
  end

  def capture(name)
    width = screen_size.first
    expect(page.evaluate_script("window.innerWidth")).to eq(width)
    page.execute_script("window.scrollTo(0, 0)")
    page.save_screenshot(@screenshot_dir.join("#{name}_#{device}.png").to_s)
    overflow = page.evaluate_script("document.documentElement.scrollWidth > document.documentElement.clientWidth")
    @layout_issues << "#{name}: horizontal overflow at #{width}px" if overflow
  end

  { desktop: [ 1280, 900 ], mobile: [ 390, 844 ] }.each do |device_name, dimensions|
    context "on #{device_name}" do
      let(:device) { device_name }
      let(:screen_size) { dimensions }

      it "b02 visual flow" do
        page.driver.browser.manage.window.resize_to(*screen_size)
        user = create(:user)
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: user.password
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        capture("b02_dashboard")
        click_button "相談を始める"
        path = consultation_path(user.consultations.in_progress.sole)
        expect(page).to have_current_path(path)
        expect(page).to have_content("AI相談チャット")
        capture("b02_chat")
        click_link "ログイン後トップ画面へ戻る"
        click_button "相談を始める"
        expect(page).to have_current_path(path)
        capture("b02_resume")
        expect(@layout_issues).to be_empty
      end

      it "checks registration, settings, sessions and protected pages" do
        page.driver.browser.manage.window.resize_to(*screen_size)
        visit root_path
        expect(page).to have_content("自分の機嫌は、自分でとれる。")
        expect(page).to have_link("ログイン", exact: true)
        expect(page).to have_link("新規登録", exact: true)
        capture("a02_home_guest")

        click_link "新規登録", exact: true
        expect(page).to have_current_path(new_user_registration_path)
        expect(page).to have_content("新規登録")
        expect(page).to have_field("メールアドレス")
        expect(page).to have_field("パスワード", exact: true)
        expect(page).to have_field("パスワード（確認）")
        expect(page).to have_link("トップ画面へ戻る")
        capture("a04_registration")

        fill_in "メールアドレス", with: "visual-invalid-#{SecureRandom.hex(4)}@example.com"
        fill_in "パスワード", with: "12345", exact: true
        fill_in "パスワード（確認）", with: "12345"
        click_button "新規登録"
        expect(page).to have_content("パスワードは6文字以上で入力してください。")
        capture("a04_registration_error")

        email = "visual-check-#{SecureRandom.hex(5)}@example.com"
        visit new_user_registration_path
        fill_in "メールアドレス", with: email
        fill_in "パスワード", with: "Test1234", exact: true
        fill_in "パスワード（確認）", with: "Test1234"
        click_button "新規登録"
        expect(page).to have_current_path(dashboard_path)
        expect(page).to have_content("アカウント登録が完了しました。")
        capture("a04_registration_success_dashboard")

        expect(page).to have_link("アカウント設定")
        expect(page).to have_button("ログアウト")
        expect(page).to have_content("今、どんなことに悩んでいますか？")

        click_link "アカウント設定"
        expect(page).to have_current_path(account_settings_path)
        expect(page).to have_content("アカウント設定")
        expect(page).to have_button("変更", disabled: true, count: 1)
        expect(page).to have_button("変更", disabled: false, count: 1)
        expect(page).to have_button("削除", disabled: true)
        expect(page).to have_link("ログイン後トップ画面へ戻る")
        capture("a06_account_settings")

        click_link "ログイン後トップ画面へ戻る"
        expect(page).to have_current_path(dashboard_path)
        click_button "ログアウト"
        expect(page).to have_current_path(root_path)
        expect(page).to have_content("ログアウトしました。")
        capture("a05_logout_home")

        click_link "ログイン", exact: true
        expect(page).to have_current_path(new_user_session_path)
        expect(page).to have_content("ログイン")
        expect(page).to have_field("メールアドレス")
        expect(page).to have_field("パスワード")
        expect(page).to have_link("新規登録")
        expect(page).to have_link("トップ画面へ戻る")
        capture("a05_login")

        fill_in "メールアドレス", with: email
        fill_in "パスワード", with: "wrong-password"
        click_button "ログイン"
        expect(page).to have_content("メールアドレスまたはパスワードが正しくありません。")
        capture("a05_login_error")

        fill_in "メールアドレス", with: email
        fill_in "パスワード", with: "Test1234"
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        expect(page).to have_content("ログインしました。")
        expect(page).to have_content("今、どんなことに悩んでいますか？")
        capture("a05_login_success_dashboard")

        click_button "ログアウト"
        expect(page).to have_current_path(root_path)
        visit dashboard_path
        expect(page).to have_current_path(new_user_session_path)
        expect(page).to have_content("ログインしてください。")
        capture("a05_unauthenticated_dashboard_redirect")

        visit account_settings_path
        expect(page).to have_current_path(new_user_session_path)
        expect(page).to have_content("ログインしてください。")
        capture("a06_unauthenticated_settings_redirect")

        expect(@layout_issues).to be_empty, @layout_issues.join("; ")
      end

      it "a07 visual flow" do
        page.driver.browser.manage.window.resize_to(*screen_size)
        user = create(:user)
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: user.password
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        click_link "アカウント設定"
        capture("a07_settings")
        click_button "変更"
        expect(page).to have_content(user.email)
        expect(page).to have_link("アカウント設定へ戻る", href: account_settings_path)
        capture("a07_form")
        fill_in "新しいメールアドレス", with: "new@example.com"
        fill_in "現在のパスワード", with: "wrong"
        click_button "変更する"
        expect(page).to have_content("現在のパスワードが正しくありません。")
        capture("a07_error")
        fill_in "現在のパスワード", with: user.password
        click_button "変更する"
        expect(page).to have_current_path(account_settings_path)
        expect(page).to have_content("メールアドレスを変更しました。")
        capture("a07_success")
        expect(@layout_issues).to be_empty
      end
    end
  end
end
