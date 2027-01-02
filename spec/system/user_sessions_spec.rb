require "rails_helper"

RSpec.describe "User sessions", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ] do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  it "signs in, reaches the dashboard, and signs out" do
    user = create(:user)

    visit root_path
    click_link "ログイン", exact: true
    expect(page).to have_current_path(new_user_session_path)

    fill_in "メールアドレス", with: user.email
    fill_in "パスワード", with: "Test1234"
    click_button "ログイン"

    expect(page).to have_current_path(dashboard_path)
    expect(page).to have_content("今、どんなことに悩んでいますか？")

    click_link "アカウント設定"
    expect(page).to have_current_path(account_settings_path)
    expect(page).to have_content("アカウント設定")
    expect(page).to have_button("変更", disabled: true, count: 0)
    expect(page).to have_button("変更", disabled: false, count: 2)
    expect(page).to have_button("削除", disabled: false, count: 1)
    click_link "ログイン後トップ画面へ戻る"
    expect(page).to have_current_path(dashboard_path)

    click_button "ログアウト"

    expect(page).to have_current_path(root_path)
    expect(page).to have_content("自分の機嫌は、自分でとれる。")
  end
end
