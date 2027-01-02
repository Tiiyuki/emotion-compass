require "rails_helper"

RSpec.describe "Withdrawal", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ] do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  [ [ 390, 844 ], [ 1280, 900 ] ].each do |width, height|
    it "cancels and then confirms withdrawal at #{width}px" do
      page.driver.browser.manage.window.resize_to(width, height)
      user = create(:user)
      visit new_user_session_path
      fill_in "メールアドレス", with: user.email
      fill_in "パスワード", with: user.password
      click_button "ログイン"
      expect(page).to have_current_path(dashboard_path)
      click_link "アカウント設定"
      click_button "削除"
      expect(page).to have_current_path(withdrawal_path)
      expect(page).to have_content("元に戻すことはできません")
      expect(page.evaluate_script("window.innerWidth")).to eq(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth")).to be(true)
      page.save_screenshot(Rails.root.join("tmp/withdrawal-#{width}.png"))
      click_link "キャンセル"
      expect(page).to have_current_path(account_settings_path)
      expect(User.exists?(user.id)).to be(true)
      click_button "削除"
      fill_in "現在のパスワード", with: user.password
      check "削除内容を確認しました"
      click_button "アカウントを削除して退会する"
      expect(page).to have_current_path(root_path)
      expect(page).to have_content("退会しました")
      expect(User.exists?(user.id)).to be(false)
    end
  end
end
