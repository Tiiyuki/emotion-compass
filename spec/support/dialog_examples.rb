RSpec.shared_context "signed in dialog" do
  let(:user) { create(:user) }
  let(:chat) { create(:consultation, user: user) }
  let(:client) { instance_double(Llm::OpenaiClient) }

  before do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
  end

  def result(**payload)
    { "status" => "completed", "output" => [
      { "type" => "message", "role" => "assistant", "content" => [
        { "type" => "output_text", "text" => payload.to_json }
      ] }
    ] }
  end
end

RSpec.shared_context "hypothesis review" do
  include_context "signed in dialog"
  let(:hypothesis) { create(:hypothesis, consultation: chat) }
  let!(:interpretation) do
    chat.messages.create!(role: :assistant, message_type: :hypothesis, content: hypothesis.content, hypothesis: hypothesis)
  end

  def rate(value)
    post consultation_feedbacks_path(chat), params: { turn: interpretation.id, rating: value }
  end
end

RSpec.shared_context "accepted interpretation" do
  include_context "hypothesis review"
  let(:items) do
    [
      { category: "emotional", title: "ひと息つく", content: "窓の外を眺める" },
      { category: "problem", title: "予定の整理", content: "今日やることを一つ書く" }
    ]
  end

  def propose(turn = chat.messages.last.id)
    post consultation_coping_proposals_path(chat), params: { turn: turn }
  end
end

RSpec.shared_context "pending proposal" do
  include_context "accepted interpretation"
  before do
    rate("accepted")
    allow(client).to receive(:generate).and_return(result(suggestions: items))
    propose
    @turn = chat.messages.last.id
  end
  let(:proposal) { hypothesis.coping_proposals.sole }
  let(:candidate) { proposal.coping_suggestions.last }

  def respond_to_proposal(response, **params)
    post consultation_coping_responses_path(chat), params: { turn: @turn, response: response }.merge(params)
  end
end
