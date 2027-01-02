require "rails_helper"

RSpec.describe "Account settings", type: :request do
  it "requires a signed-in user" do
    get account_settings_path

    expect(response).to redirect_to(new_user_session_path)
  end

  it "shows the settings and the withdrawal confirmation route" do
    user = create(:user)
    post user_session_path, params: { user: { email: user.email, password: "Test1234" } }

    get account_settings_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("アカウント設定", "メールアドレス変更", "パスワード変更", "アカウント削除", "ログイン後トップ画面へ戻る")
    expect(response.body).to include(edit_email_change_path, edit_password_change_path)
    expect(response.body).to include(withdrawal_path)
    expect(response.body.scan(/<button[^>]*disabled/)).to be_empty
    expect(response.body).to include("href=\"#{account_settings_path}\"")
  end
end
