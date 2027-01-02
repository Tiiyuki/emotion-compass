require "rails_helper"
require_relative "../support/dialog_examples"

RSpec.describe "Hypotheses", type: :request do
  include_context "signed in dialog"
  let(:answer) { create(:message, :from_user, consultation: chat) }

  def generate(turn = answer.id)
    post consultation_hypotheses_path(chat), params: { turn: turn }
  end

  it "uses history and confirmed facts and saves one tentative interpretation" do
    ConfirmedFact.register_for(consultation: chat, message: answer, content: answer.content)
    get consultation_path(chat)
    expect(response.body).to include("仮説を生成中")
    expect(client).to receive(:generate).once do |input:, **|
      context = JSON.parse(input.last[:content])
      expect(context["history"].last["id"]).to eq(answer.id)
      expect(context["confirmed_facts"].sole["content"]).to eq(answer.content)
      result(factor: "失敗したくない気持ち")
    end
    generate
    hypothesis = chat.hypotheses.sole
    expect(hypothesis).to be_pending
    expect(chat.messages.last).to have_attributes(content: hypothesis.content, hypothesis: hypothesis)
    follow_redirect!
    expect(response.body).to include("失敗したくない気持ち", "かもしれません")
    generate
    expect(response).to have_http_status(:conflict)
  end

  it "rejects malformed or diagnostic text before saving" do
    answer
    [ nil, " ", "うつ病です", "統合失調症", "あなたが原因だ", "不安に違いない", "a\u0000b", "断定。" ].each do |factor|
      allow(client).to receive(:generate).and_return(result(factor: factor))
      expect { generate }.not_to change(Message, :count)
      expect(flash[:alert]).to be_present
    end
    expect(chat.hypotheses).to be_empty
  end

  it "denies missing history, foreign and closed chats" do
    generate(0)
    expect(response).to have_http_status(:conflict)
    post consultation_hypotheses_path(create(:consultation))
    expect(response).to have_http_status(:not_found)
    answer
    chat.update!(status: :ended, ended_at: Time.current)
    generate
    expect(response).to have_http_status(:conflict)
  end
end
