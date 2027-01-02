require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Proposal invalidation", type: :request do
  include_context "pending proposal"

  def correct
    post consultation_corrections_path(chat), params: { turn: chat.messages.last.id, correction: "理由は別にあります" }
  end

  it "invalidates only pending suggestions and blocks stale submissions" do
    correct
    expect(proposal.reload).to be_response_invalidated
    expect(chat.messages.correction.sole.hypothesis).to eq(hypothesis)
    follow_redirect!
    expect(response.body).to include("この提案は選択できません")
    expect(response.body).not_to include("試してみたい")
    respond_to_proposal("try", candidate_id: candidate.id)
    expect(response).to have_http_status(:conflict)
    expect(candidate.reload).not_to be_selected
  end

  it "rejects an invalidated group even when turn still matches" do
    proposal.update!(response: :invalidated)
    %w[another defer try].each do |value|
      respond_to_proposal(value, **(value == "try" ? { candidate_id: candidate.id } : {}))
      expect(response).to have_http_status(:conflict)
    end
    expect(chat.messages.coping_response).to be_empty
  end

  it "keeps a previous selection and history on correction" do
    respond_to_proposal("try", candidate_id: candidate.id)
    correct
    expect(proposal.reload).to be_response_try
    expect(candidate.reload).to be_selected
    expect(chat.messages.coping_response.count).to eq(1)
    expect(chat.messages.last).to be_correction
  end

  it "restores the pending proposal when saving the correction fails" do
    original = proposal
    expect_any_instance_of(Message).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)
    correct
    expect(response).to have_http_status(422)
    expect(original.reload).to be_response_pending
    expect(chat.messages.last.id).to eq(@turn)
    expect(chat.messages.correction).to be_empty
  end

  it "leaves pending proposals for other hypotheses and consultations untouched" do
    others = [ chat, create(:consultation) ].map do |consultation|
      other = create(:hypothesis, consultation: consultation, feedback: :accepted).coping_proposals.build
      items.each { |item| other.coping_suggestions.build(item) }
      other.save!
      other
    end
    correct
    expect(response).to redirect_to(chat)
    expect(proposal.reload).to be_response_invalidated
    others.each { |other| expect(other.reload).to be_response_pending }
  end

  it "leaves a pending proposal usable on invalid correction" do
    post consultation_corrections_path(chat), params: { turn: @turn, correction: " " }
    expect(response).to have_http_status(422)
    expect(proposal.reload).to be_response_pending
  end
end
