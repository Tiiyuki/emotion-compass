require "rails_helper"

RSpec.describe "Consultation history", type: :request do
  let(:user) { create(:user) }
  let(:consultation) { create(:consultation, user: user) }

  it "requires authentication and denies another user's consultation" do
    other_consultation = create(:consultation)
    get consultation_path(other_consultation)
    expect(response).to redirect_to(new_user_session_path)

    post user_session_path, params: { user: { email: user.email, password: user.password } }
    get consultation_path(other_consultation)
    expect(response).to have_http_status(:not_found)
  end

  it "renders an empty history and consultation state" do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    get consultation_path(consultation)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("相談中", "この相談にはまだメッセージがありません。")
  end

  it "renders history ordered by created_at and id and escapes content" do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    instant = Time.zone.parse("2026-12-28 12:00:00")
    first = create(:message, :from_ai, consultation: consultation, content: "先の質問", created_at: instant)
    second = create(:message, :from_user, consultation: consultation, content: "<script>alert(1)</script>", created_at: instant)
    get consultation_path(consultation)
    expect(response.body.index("data-message-id=\"#{first.id}\"")).to be < response.body.index("data-message-id=\"#{second.id}\"")
    expect(response.body).to include("AI", "あなた", "&lt;script&gt;")
    expect(response.body).not_to include("<script>alert(1)</script>")
  end

  it "renders multiple proposal groups and confirmed facts without Bullet warnings" do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    2.times do |index|
      answer = create(:message, :from_user, consultation: consultation, content: "回答#{index}")
      ConfirmedFact.register_for(consultation: consultation, message: answer, content: answer.content)
      hypothesis = create(:hypothesis, consultation: consultation, feedback: :accepted)
      consultation.messages.create!(role: :assistant, message_type: :hypothesis, hypothesis: hypothesis, content: hypothesis.content)
      proposal = hypothesis.coping_proposals.build(response: index.zero? ? :defer : :pending)
      %i[emotional problem].each do |category|
        proposal.coping_suggestions.build(category: category, title: "候補#{index}", content: "方法")
      end
      proposal.save!
      consultation.messages.create!(role: :assistant, message_type: :coping_proposal, coping_proposal: proposal, content: "提案")
    end

    expect(Bullet.enable?).to be(true)
    get consultation_path(consultation)
    expect(response).to have_http_status(:ok)
    expect(response.body.scan('class="coping-option"').size).to eq(4)
    expect(response.body).to include("確認済みの事実", "候補0", "候補1")
  end

  it "shows the ended consultation state and keeps existing history" do
    finished = create(:consultation, :ended, user: user, ended_at: Time.current)
    create(:message, :from_ai, consultation: finished, content: "保存済み")
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    get consultation_path(finished)
    expect(response.body).to include("相談終了", "保存済み")
  end
end
