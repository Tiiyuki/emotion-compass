require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Coping alternatives", type: :request do
  include_context "pending proposal"

  it "creates a different group and keeps the old group and response" do
    replacements = items.map { |item| item.merge(title: "別の#{item[:title]}", content: "別の#{item[:content]}") }
    expect(client).to receive(:generate).once do |input:, **|
      expect(JSON.parse(input.last[:content])["previous"].flatten).to include("予定の整理")
      result(suggestions: replacements)
    end
    original = proposal
    respond_to_proposal("another")
    expect(original.coping_suggestions.pluck(:title)).to eq(items.pluck(:title))
    expect(original.reload).to be_response_another
    expect(chat.messages.coping_response.sole.coping_proposal).to eq(original)
    expect(hypothesis.coping_proposals.count).to eq(2)
    expect(chat.messages.last.coping_proposal).to be_response_pending
    follow_redirect!
    expect(response.body).to include("別の予定の整理", "別の方法がいい")
    respond_to_proposal("another")
    expect(response).to have_http_status(:conflict)
  end

  it "keeps the original group on upstream errors or repeated suggestions" do
    respond_to_proposal("another")
    expect(flash[:alert]).to be_present
    allow(client).to receive(:generate).and_raise(Llm::OpenaiClient::RequestError)
    respond_to_proposal("another")
    expect(flash[:alert]).to be_present
    expect(proposal.reload).to be_response_pending
    expect(chat.messages.coping_response).to be_empty
    expect(chat.messages.last.id).to eq(@turn)
  end

  it "defers without selection or generation and can continue" do
    expect(client).not_to receive(:generate)
    respond_to_proposal("defer")
    expect(proposal.reload).to be_response_defer
    expect(proposal.coping_suggestions.where(selected: true)).to be_empty
    expect(chat.messages.coping_response.sole.content).to eq("今は考えたくない")
    follow_redirect!
    expect(response.body).to include("質問を生成する")
  end

  it "continues with a question after deferral and blocks repeated answers" do
    respond_to_proposal("defer")
    respond_to_proposal("defer")
    expect(response).to have_http_status(:conflict)
    expect(chat.messages.coping_response.count).to eq(1)
    expect(client).to receive(:generate).once.and_return(result(question: "気分は？", example: "平気", choices: %w[普通 安心]))
    post consultation_questions_path(chat), params: { turn: chat.messages.last.id }
    expect(chat.messages.last).to be_question
  end

  it "blocks foreign, ended and unauthenticated requests without generating" do
    expect(client).not_to receive(:generate)
    post consultation_coping_responses_path(create(:consultation)), params: { turn: @turn, response: "another" }
    expect(response).to have_http_status(:not_found)
    chat.update!(status: :ended, ended_at: Time.current)
    respond_to_proposal("defer")
    expect(response).to have_http_status(:conflict)
    delete destroy_user_session_path
    respond_to_proposal("another")
    expect(response).to redirect_to(new_user_session_path)
    expect(proposal.reload).to be_response_pending
    expect(chat.messages.coping_response).to be_empty
  end

  it "rejects conflicting and unknown parameters" do
    %w[another defer invalidated].each do |value|
      respond_to_proposal(value, candidate_id: candidate.id)
      expect(response).to have_http_status(422)
    end
    expect(proposal.reload).to be_response_pending
  end
end
