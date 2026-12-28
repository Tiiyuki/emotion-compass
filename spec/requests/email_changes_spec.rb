require "rails_helper"

RSpec.describe "Email change", type: :request do
  let(:user) { create(:user) }

  def change_email(email, password)
    patch email_change_path, params: { user: { email: email, current_password: password } }
  end

  it "requires authentication" do
    get edit_email_change_path
    expect(response).to redirect_to(new_user_session_path)
    change_email("new@example.com", "wrong")
    expect(response).to redirect_to(new_user_session_path)
  end

  context "when signed in" do
    before { post user_session_path, params: { user: { email: user.email, password: user.password } } }

    it "updates only the signed-in user's email without sending mail" do
      expect do
        patch email_change_path, params: { user: { email: "new@example.com", current_password: user.password,
                                                 password: "unexpected" } }
      end.not_to change(ActionMailer::Base.deliveries, :size)
      expect(response).to redirect_to(account_settings_path)
      expect(user.reload.email).to eq("new@example.com")
      expect(user.valid_password?("Test1234")).to be(true)
    end

    it "rejects an address already in use" do
      other = create(:user)
      expect { change_email(other.email.upcase, "Test1234") }.not_to change { user.reload.email }
      expect(response).to have_http_status(422)
      expect(response.body).to include("メールアドレスはすでに使用されています。")
    end

    [
      [ "new@example.com", "wrong", "現在のパスワードが正しくありません。" ],
      [ "new@example.com", "", "現在のパスワードを入力してください。" ],
      [ "invalid", "Test1234", "メールアドレスは正しい形式で入力してください。" ],
      [ "", "Test1234", "メールアドレスを入力してください。" ]
    ].each do |email, password, message|
      it "reports #{message}" do
        expect { change_email(email, password) }.not_to change { user.reload.email }
        expect(response).to have_http_status(422)
        expect(response.body).to include(user.email, message)
      end
    end
  end
end
