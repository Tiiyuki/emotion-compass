require "rails_helper"

RSpec.describe "Consultation ending", type: :request do
  let(:user) { create(:user) }
  let(:chat) { create(:consultation, user: user) }

  before do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
  end

  it "requires explicit confirmation of the current turn and ownership" do
    post consultation_ending_path(chat), params: { turn: 0 }
    expect(response).to have_http_status(422)
    post consultation_ending_path(chat), params: { turn: 1, confirm: "yes" }
    expect(response).to have_http_status(:conflict)
    post consultation_ending_path(create(:consultation)), params: { turn: 0, confirm: "yes" }
    expect(response).to have_http_status(:not_found)
    expect(chat.reload).to be_in_progress
    expect(chat.ended_at).to be_nil
  end

  it "ends once and blocks every later mutation" do
    answer = create(:message, :from_user, consultation: chat)
    fact = ConfirmedFact.register_for(consultation: chat, message: answer, content: answer.content)
    question = create(:message, :from_ai, consultation: chat, choices: %w[はい いいえ])
    params = { turn: question.id, confirm: "yes" }
    expect(Llm::OpenaiClient).not_to receive(:new)
    post consultation_ending_path(chat), params: params
    expect(response).to redirect_to(dashboard_path)
    expect(chat.reload).to be_ended
    ended_at = chat.ended_at
    expect(ended_at).to be_within(5.seconds).of(Time.current)
    [
      [ consultation_ending_path(chat), {} ],
      [ consultation_answers_path(chat), { choice: "はい" } ],
      [ consultation_answers_path(chat), { content: "追加" } ],
      [ consultation_questions_path(chat), {} ],
      [ consultation_confirmed_facts_path(chat), { message_id: answer.id } ]
    ].each do |path, extra|
      post path, params: params.merge(extra)
      expect(response).to have_http_status(:conflict)
    end
    patch consultation_confirmed_fact_path(chat, fact), params: params
    expect(response).to have_http_status(:conflict)
    expect(chat.reload.ended_at).to eq(ended_at)
    expect(chat.messages.count).to eq(2)
    expect(chat.confirmed_facts.sole).to eq(fact)
    get consultation_path(chat)
    expect(response.body).not_to include("相談を終了する", "送信する", "この事実を訂正する")
  end
end
