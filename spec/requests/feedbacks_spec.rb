require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Hypothesis feedback", type: :request do
  include_context "hypothesis review"

  it "records acceptance once and moves to coping" do
    get consultation_path(chat)
    expect(response.body).to include("納得できる", "少し違う", "分からない")
    rate("accepted")
    expect(hypothesis.reload).to be_accepted
    expect(chat.messages.feedback.sole).to have_attributes(hypothesis: hypothesis, content: "納得できる")
    follow_redirect!
    expect(response.body).to include("対処方法")
    expect(response.body).not_to include("質問を生成する")
    post consultation_questions_path(chat), params: { turn: chat.messages.last.id }
    expect(response).to have_http_status(:conflict)
    expect { rate("unsure") }.not_to change(Message, :count)
    expect(response).to have_http_status(:conflict)
    expect(hypothesis.reload).to be_accepted
  end

  %w[disagreed unsure].each do |rating|
    it "allows a follow-up question for #{rating}" do
      rate(rating)
      expect(hypothesis.reload.feedback).to eq(rating)
      expect(chat.messages.feedback.sole).to have_attributes(
        hypothesis: hypothesis, content: Hypothesis::RATINGS.fetch(rating), role: "user", input_type: "choice")
      follow_redirect!
      expect(response.body).to include("質問を生成する")
      expect(client).to receive(:generate).and_return(result(question: "たとえば？", example: "昨日", choices: %w[昨日 今日]))
      post consultation_questions_path(chat), params: { turn: chat.messages.last.id }
      expect(chat.messages.last).to be_question
    end
  end

  it "requires authentication before recording a rating" do
    delete destroy_user_session_path
    rate("accepted")
    expect(response).to redirect_to(new_user_session_path)
    expect(hypothesis.reload).to be_pending
    expect(chat.messages.feedback).to be_empty
  end

  it "denies invalid ratings, other users and closed chats" do
    rate("pending")
    expect(response).to have_http_status(422)
    post consultation_feedbacks_path(create(:consultation)), params: { rating: "accepted" }
    expect(response).to have_http_status(:not_found)
    chat.update!(status: :ended, ended_at: Time.current)
    rate("accepted")
    expect(response).to have_http_status(:conflict)
    expect(hypothesis.reload).to be_pending
    expect(chat.messages.feedback).to be_empty
  end
end
