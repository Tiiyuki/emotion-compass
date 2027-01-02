require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Coping proposals", type: :request do
  include_context "accepted interpretation"

  it "persists both categories for the accepted interpretation only once" do
    rate("accepted")
    turn = chat.messages.last.id
    follow_redirect!
    expect(response.body).to include("対処方法を生成中")
    expect(client).to receive(:generate).once do |input:, **|
      expect(JSON.parse(input.last[:content])["accepted_hypothesis"]).to eq(hypothesis.content)
      result(suggestions: items)
    end
    propose(turn)
    proposal = hypothesis.coping_proposals.sole
    expect(proposal.coping_suggestions.count).to eq(2)
    expect(chat.messages.last.coping_proposal).to eq(proposal)
    follow_redirect!
    expect(response.body).to include("感情面", "問題解決面", "予定の整理", "窓の外を眺める")
    propose(turn)
    expect(response).to have_http_status(:conflict)
  end

  it "allows three candidates and ignores injected selection" do
    rate("accepted")
    third = items.first.merge(title: "休憩", content: "お茶を飲む", selected: true)
    allow(client).to receive(:generate).and_return(result(suggestions: items + [ third ]))
    propose
    expect(hypothesis.coping_proposals.sole.coping_suggestions.pluck(:selected)).to eq([ false, false, false ])
    follow_redirect!
    expect(response.body).to include("ひと息つく", "予定の整理", "休憩")
    expect(response.body.scan('class="coping-option"').size).to eq(3)
  end

  it "leaves no partial data on a request failure and allows retry" do
    rate("accepted")
    turn = chat.messages.last.id
    allow(client).to receive(:generate).and_raise(Llm::OpenaiClient::RequestError)
    expect { propose(turn) }.not_to change { [ CopingProposal.count, CopingSuggestion.count, Message.count ] }
    expect(flash[:alert]).to be_present
    allow(client).to receive(:generate).and_return(result(suggestions: items))
    propose(turn)
    expect(hypothesis.coping_proposals.sole.coping_suggestions.size).to eq(2)
  end

  it "rolls back both the group and its candidates if the proposal message fails" do
    rate("accepted")
    original_hypothesis = hypothesis.reload.attributes
    original_history = chat.messages.reload.map(&:attributes)
    expect(client).to receive(:generate).once.and_return(result(suggestions: items))

    expect_any_instance_of(Message).to receive(:save!) do |message|
      expect(message).to have_attributes(consultation_id: chat.id, role: "assistant", message_type: "coping_proposal")
      saved = hypothesis.coping_proposals.reload.sole
      expect(message.coping_proposal_id).to eq(saved.id)
      expect(saved.coping_suggestions.pluck(:title)).to eq(items.pluck(:title))
      raise ActiveRecord::RecordInvalid, message
    end

    expect { propose }.not_to change(CopingSuggestion, :count)
    expect(response).to have_http_status(422)
    expect(hypothesis.coping_proposals.reload).to be_empty
    expect(hypothesis.reload.attributes).to eq(original_hypothesis)
    expect(chat.messages.reload.map(&:attributes)).to eq(original_history)
    expect(chat.messages.last).to be_feedback
  end

  it "blocks an existing pending proposal even with a current turn" do
    rate("accepted")
    proposal = hypothesis.reload.coping_proposals.build
    items.each { |item| proposal.coping_suggestions.build(item) }
    proposal.save!
    expect(client).not_to receive(:generate)
    expect { propose }.not_to change { [ CopingProposal.count, CopingSuggestion.count, Message.count ] }
    expect(response).to have_http_status(:conflict)
  end

  it "rejects an unsure rating" do
    rate("unsure")
    follow_redirect!
    expect(response.body).not_to include("対処方法を提案してもらう")
    propose
    expect(response).to have_http_status(:conflict)
  end

  it "requires authentication even after acceptance" do
    rate("accepted")
    delete destroy_user_session_path
    propose
    expect(response).to redirect_to(new_user_session_path)
    expect(hypothesis.coping_proposals).to be_empty
  end

  it "rejects invalid groups before writing anything" do
    rate("accepted")
    [ [ items.first, items.last.merge(title: items.first[:title]) ], [ items.first, items.last.merge(content: " ") ],
      nil, items.take(1), items * 2, [ nil, nil ], [ items.first ] * 2,
      [ items.first, items.last.merge(title: "a\u0000b") ], [ items.first, items.last.merge(category: "bad") ] ].each do |bad|
      allow(client).to receive(:generate).and_return(result(suggestions: bad))
      expect { propose }.not_to change(Message, :count)
      expect(flash[:alert]).to be_present
    end
    expect(hypothesis.coping_proposals).to be_empty
  end

  it "blocks foreign, pending, rejected and ended proposals" do
    post consultation_coping_proposals_path(create(:consultation))
    expect(response).to have_http_status(:not_found)
    propose
    expect(response).to have_http_status(:conflict)
    rate("disagreed")
    propose
    expect(response).to have_http_status(:conflict)
    chat.update!(status: :ended, ended_at: Time.current)
    propose
    expect(response).to have_http_status(:conflict)
  end
end
