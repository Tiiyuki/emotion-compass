require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Coping responses", type: :request do
  include_context "pending proposal"

  it "selects one offered item and allows the conversation to resume" do
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(proposal.reload).to be_response_try
    expect(proposal.coping_suggestions.where(selected: true).sole).to eq(candidate)
    expect(chat.messages.coping_response.sole.content).to include(candidate.title)
    follow_redirect!
    expect(response.body).to include("選択済み", "質問を生成する")
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(response).to have_http_status(:conflict)
    expect(chat.messages.coping_response.count).to eq(1)
    expect(proposal.coping_suggestions.where(selected: true).sole).to eq(candidate)
    allow(client).to receive(:generate).and_return(result(question: "気分は？", example: "平気", choices: %w[普通 安心]))
    post consultation_questions_path(chat), params: { turn: chat.messages.last.id }
    expect(chat.messages.last).to be_question
  end

  it "rejects missing, multiple, unrelated and tampered choices" do
    other = create(:hypothesis, feedback: :accepted).coping_proposals.build
    items.each { |item| other.coping_suggestions.build(item) }
    other.save!
    [ nil, [ candidate.id ], proposal.coping_suggestions.ids, other.coping_suggestions.first.id, "#{candidate.id}x" ].each do |id|
      respond_to_proposal("try", candidate_id: id)
      expect(response).to have_http_status(422)
    end
    expect(proposal.reload).to be_response_pending
    expect(chat.messages.coping_response).to be_empty
  end

  it "rejects an invalid response even for an offered candidate" do
    respond_to_proposal("invalid", candidate_id: candidate.id)
    expect(response).to have_http_status(422)
    expect(proposal.reload).to be_response_pending
    expect(candidate.reload).not_to be_selected
    expect(chat.messages.coping_response).to be_empty
  end

  it "requires authentication" do
    delete destroy_user_session_path
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(response).to redirect_to(new_user_session_path)
    expect(proposal.reload).to be_response_pending
    expect(candidate.reload).not_to be_selected
    expect(chat.messages.coping_response).to be_empty
  end

  it "rolls back the proposal and selected flag when history cannot be saved" do
    allow_any_instance_of(Message).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(flash[:alert]).to be_present
    expect(proposal.reload).to be_response_pending
    expect(candidate.reload).not_to be_selected
    expect(chat.messages.coping_response).to be_empty
  end

  it "cannot answer another user's or an ended consultation" do
    post consultation_coping_responses_path(create(:consultation)), params: { candidate_id: candidate.id }
    expect(response).to have_http_status(:not_found)
    chat.update!(status: :ended, ended_at: Time.current)
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(response).to have_http_status(:conflict)
    expect(proposal.reload).to be_response_pending
  end
end
