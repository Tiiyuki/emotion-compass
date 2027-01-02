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
