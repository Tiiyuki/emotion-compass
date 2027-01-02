require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Hypothesis corrections", type: :request do
  include_context "hypothesis review"

  def correct(turn, text)
    post consultation_corrections_path(chat), params: { turn: turn, correction: text }
  end

  it "links corrections to the previous interpretation and keeps both ratings" do
    rate("disagreed")
    feedback = chat.messages.last
    follow_redirect!
    expect(response.body).to include("訂正を伝える")
    correct(feedback.id, "時間が足りない")
    correction = chat.messages.last
    expect(correction).to have_attributes(hypothesis: hypothesis, message_type: "correction")
    correct(feedback.id, "重複")
    expect(response).to have_http_status(:conflict)
    expect(client).to receive(:generate) do |input:, **|
      entry = JSON.parse(input.last[:content])["history"].last
      expect(entry).to include("content" => "時間が足りない", "hypothesis_id" => hypothesis.id, "message_type" => "correction")
      result(factor: "締め切りへの焦り")
    end
    post consultation_hypotheses_path(chat), params: { turn: correction.id }
    post consultation_feedbacks_path(chat), params: { turn: chat.messages.last.id, rating: "accepted" }
    expect(chat.hypotheses.order(:id).pluck(:feedback)).to eq(%w[disagreed accepted])
    expect(chat.messages.feedback.pluck(:content)).to eq(%w[少し違う 納得できる])
    expect(hypothesis.reload.content).to eq(interpretation.content)
  end

  it "requires authentication and a current feedback message" do
    correct(interpretation.id, "違います")
    expect(response).to have_http_status(:conflict)
    rate("accepted")
    delete destroy_user_session_path
    correct(chat.messages.last.id, "違います")
    expect(response).to redirect_to(new_user_session_path)
    expect(chat.messages.correction).to be_empty
  end

  it "uses the correction in the next question" do
    rate("unsure")
    correct(chat.messages.last.id, "  時間が足りない  ")
    expect(client).to receive(:generate) do |input:, **|
      expect(JSON.parse(input.last[:content])["history"].last).to include(
        "message_type" => "correction", "content" => "時間が足りない", "hypothesis_id" => hypothesis.id)
      result(question: "いつ焦りますか？", example: "朝", choices: %w[朝 夜])
    end
    post consultation_questions_path(chat), params: { turn: chat.messages.last.id }
    expect(chat.messages.last).to be_question
  end

  it "rejects empty, malformed, foreign and closed corrections" do
    rate("unsure")
    turn = chat.messages.last.id
    [ "　", "a\u0000b", [ "内容" ] ].each do |text|
      correct(turn, text)
      expect(response).to have_http_status(422)
    end
    post consultation_corrections_path(create(:consultation))
    expect(response).to have_http_status(:not_found)
    chat.update!(status: :ended, ended_at: Time.current)
    correct(turn, "違います")
    expect(response).to have_http_status(:conflict)
    expect(chat.messages.correction).to be_empty
  end
end
