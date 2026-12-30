require "rails_helper"

RSpec.describe "Withdrawal", type: :request do
  let(:user) { create(:user) }
  let(:other) { create(:user) }
  let(:valid) { { current_password: user.password, confirm: "1" } }

  def login
    post user_session_path, params: { user: { email: user.email, password: user.password } }
  end

  def history(owner)
    chat = create(:consultation, user: owner)
    answer = create(:message, :from_user, consultation: chat)
    fact = ConfirmedFact.register_for(consultation: chat, message: answer, content: answer.content)
    hypothesis = create(:hypothesis, consultation: chat, feedback: :accepted)
    proposal = hypothesis.coping_proposals.build
    %i[emotional problem].each do |category|
      proposal.coping_suggestions.build(category: category, title: "休憩", content: "お茶を飲む")
    end
    proposal.save!
    message = chat.messages.create!(role: :assistant, message_type: :coping_proposal, coping_proposal: proposal, content: "提案")
    [ owner, chat, answer, fact, hypothesis, proposal, message, *proposal.coping_suggestions ]
  end

  it "requires a session even for a direct Devise delete" do
    get withdrawal_path
    expect(response).to redirect_to(new_user_session_path)
    delete user_registration_path, params: valid
    expect(response).to redirect_to(new_user_session_path)
    expect(User.exists?(user.id)).to be(true)
  end

  it "rejects missing confirmation, malformed or incorrect passwords" do
    login
    [ { confirm: "0" }, { current_password: nil }, { current_password: [ user.password ] },
      { current_password: "wrong" } ].each do |invalid|
      delete user_registration_path, params: valid.merge(invalid)
      expect(response).to have_http_status(422)
      expect(response.body).to include("入力を確認してください")
      expect(response.body).not_to include(user.password)
      expect(User.exists?(user.id)).to be(true)
    end
  end

  it "removes only the authenticated user's full history and signs out" do
    records = history(user) + [ create(:consultation, :ended, user: user, ended_at: Time.current) ]
    untouched = history(other)
    login
    delete user_registration_path, params: valid.merge(id: other.id)
    expect(response).to redirect_to(root_path)
    records.each { |record| expect(record.class.exists?(record.id)).to be(false) }
    untouched.each { |record| expect(record.class.exists?(record.id)).to be(true) }
    get dashboard_path
    expect(response).to redirect_to(new_user_session_path)
    delete user_registration_path, params: valid
    expect(response).to redirect_to(new_user_session_path)
  end

  it "rejects the same credentials after a successful withdrawal" do
    login
    expect(response).to redirect_to(dashboard_path)

    delete user_registration_path, params: valid
    expect(response).to redirect_to(root_path)
    expect(request.env["warden"].authenticated?(:user)).to be false

    login
    expect(response).to have_http_status(:unprocessable_content)
    expect(request.env["warden"].authenticated?(:user)).to be false
    get dashboard_path
    expect(response).to redirect_to(new_user_session_path)
  end

  it "restores every related row on a late failure and stays signed in" do
    records = history(user)
    login
    allow_any_instance_of(User).to receive(:destroy!).and_raise(ActiveRecord::RecordNotDestroyed)
    delete user_registration_path, params: valid
    expect(response).to have_http_status(422)
    expect(response.body).to include("退会処理に失敗しました")
    records.each { |record| expect(record.class.exists?(record.id)).to be(true) }
    get account_settings_path
    expect(response).to have_http_status(:ok)
  end
end
