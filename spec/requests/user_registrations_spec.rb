require "rails_helper"

RSpec.describe "User registrations", type: :request do
  let(:valid_attributes) { attributes_for(:user) }

  describe "GET /users/sign_up" do
    it "displays the registration form" do
      get new_user_registration_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("新規登録")
    end
  end

  describe "POST /users" do
    it "registers and automatically signs in the user" do
      expect {
        post user_registration_path, params: { user: valid_attributes }
      }.to change(User, :count).by(1)

      user = User.find_by!(email: valid_attributes[:email])

      expect(user.encrypted_password).to be_present
      expect(user.encrypted_password).not_to eq(valid_attributes[:password])
      expect(user.valid_password?(valid_attributes[:password])).to be true
      expect(request.env["warden"].user(:user)).to eq(user)
      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(dashboard_path)

      follow_redirect!

      expect(response.body).to include("アカウント登録が完了しました。")
      expect(request.env["warden"].user(:user)).to eq(user)
    end

    invalid_cases = {
      "blank email" => [
        { email: "" },
        "メールアドレスを入力してください。"
      ],
      "invalid email" => [
        { email: "invalid" },
        "メールアドレスは正しい形式で入力してください。"
      ],
      "blank password" => [
        { password: "", password_confirmation: "" },
        "パスワードを入力してください。"
      ],
      "short password" => [
        { password: "12345", password_confirmation: "12345" },
        "パスワードは6文字以上で入力してください。"
      ],
      "mismatched confirmation" => [
        { password_confirmation: "Different123" },
        "パスワード（確認）が一致しません。"
      ],
      "blank confirmation" => [
        { password_confirmation: "" },
        "パスワード（確認）が一致しません。"
      ]
    }

    invalid_cases.each do |name, (attributes, message)|
      it "rejects #{name}" do
        expect {
          post user_registration_path,
               params: { user: valid_attributes.merge(attributes) }
        }.not_to change(User, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(message)
        expect(request.env["warden"].authenticated?(:user)).to be false
      end
    end

    it "rejects a duplicate email address" do
      existing_user = create(:user)

      expect {
        post user_registration_path,
             params: { user: valid_attributes.merge(email: existing_user.email) }
      }.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("メールアドレスはすでに使用されています。")
    end
  end
end
