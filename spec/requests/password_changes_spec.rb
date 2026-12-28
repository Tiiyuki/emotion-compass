require "rails_helper"

RSpec.describe "Password change", type: :request do
  let(:user) { create(:user) }
  let(:valid_params) { { user: { current_password: "Test1234", password: "Newpass123", password_confirmation: "Newpass123" } } }

  it "requires authentication" do
    get edit_password_change_path
    expect(response).to redirect_to(new_user_session_path)
    patch password_change_path, params: valid_params
    expect(response).to redirect_to(new_user_session_path)
  end

  context "when signed in" do
    before { post user_session_path, params: { user: { email: user.email, password: "Test1234" } } }

    it "changes only the password and returns to settings" do
      old_email = user.email
      patch password_change_path, params: valid_params
      expect(response).to redirect_to(account_settings_path)
      expect(user.reload.email).to eq(old_email)
      expect(user.valid_password?("Newpass123")).to be(true)
    end

    [
      [ "wrong", "Newpass123", "Newpass123", "現在のパスワードが正しくありません。" ],
      [ "Test1234", "short", "short", "パスワードは6文字以上で入力してください。" ],
      [ "Test1234", "Newpass123", "different", "パスワード（確認）が一致しません。" ],
      [ "Test1234", "", "", "パスワードを入力してください。" ]
    ].each do |current, password, confirmation, message|
      it "rejects invalid input with #{message}" do
        patch password_change_path, params: { user: { current_password: current, password: password, password_confirmation: confirmation } }
        expect(response).to have_http_status(:unprocessable_content)
        expect(user.reload.valid_password?("Test1234")).to be(true)
        expect(response.body).to include(message)
      end
    end
  end
end
