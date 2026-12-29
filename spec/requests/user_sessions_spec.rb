require "rails_helper"

RSpec.describe "User sessions", type: :request do
  let(:user) { create(:user) }
  let(:authentication_failure_message) { "メールアドレスまたはパスワードが正しくありません。" }

  describe "POST /users/sign_in" do
    it "signs in a user and redirects to the dashboard" do
      post user_session_path, params: {
        user: { email: user.email, password: "Test1234" }
      }

      expect(response).to redirect_to(dashboard_path)
      expect(request.env["warden"].user(:user)).to eq(user)

      follow_redirect!

      expect(response.body).to include("ログインしました。")
    end

    it "rejects invalid credentials without signing in" do
      post user_session_path, params: {
        user: { email: user.email, password: "wrong-password" }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(request.env["warden"].authenticated?(:user)).to be false
      expect(response.body).to include(authentication_failure_message)
    end

    it "shows the same error for an unregistered email address" do
      post user_session_path, params: {
        user: { email: "unknown-user@example.com", password: "Test1234" }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(request.env["warden"].authenticated?(:user)).to be false
      expect(response.body).to include(authentication_failure_message)
    end
  end

  describe "DELETE /users/sign_out" do
    it "signs out the user and redirects to the home page" do
      post user_session_path, params: {
        user: { email: user.email, password: "Test1234" }
      }

      delete destroy_user_session_path

      expect(response).to redirect_to(root_path)
      expect(request.env["warden"].authenticated?(:user)).to be false

      follow_redirect!

      expect(response.body).to include("ログアウトしました。")
    end
  end

  describe "GET /dashboard" do
    it "redirects a signed-out user to the sign-in page" do
      get dashboard_path

      expect(response).to redirect_to(new_user_session_path)

      follow_redirect!

      expect(response.body).to include("ログインしてください。")
    end

    it "allows a signed-in user to view the dashboard" do
      post user_session_path, params: {
        user: { email: user.email, password: "Test1234" }
      }

      get dashboard_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("今、どんなことに悩んでいますか？")
    end
  end
end
