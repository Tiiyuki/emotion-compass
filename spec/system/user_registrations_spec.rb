require "rails_helper"

RSpec.describe "User registrations", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ] do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  it "navigates between the home and registration pages" do
    visit root_path

    click_link "新規登録", exact: true
    expect(page).to have_current_path(new_user_registration_path)

    click_link "トップ画面へ戻る"
    expect(page).to have_current_path(root_path)

    click_link "新規登録して始める"
    expect(page).to have_current_path(new_user_registration_path)
  end

  it "registers a user through the browser" do
    visit new_user_registration_path

    fill_in "メールアドレス", with: "browser-user@example.com"
    fill_in "パスワード", with: "Test1234", exact: true
    fill_in "パスワード（確認）", with: "Test1234"

    click_button "新規登録"

    expect(page).to have_current_path(dashboard_path)
    expect(page).to have_content("アカウント登録が完了しました。")
  end

  it "displays validation errors through the browser" do
    visit new_user_registration_path

    fill_in "メールアドレス", with: "browser-user@example.com"
    fill_in "パスワード", with: "12345", exact: true
    fill_in "パスワード（確認）", with: "12345"

    click_button "新規登録"

    expect(page).to have_content("パスワードは6文字以上で入力してください。")
    expect(User.exists?(email: "browser-user@example.com")).to be false
  end
end
