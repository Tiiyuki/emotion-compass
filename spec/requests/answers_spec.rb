require "rails_helper"

RSpec.describe "Answers", type: :request do
  let(:user) { create(:user) }
  let(:chat) { create(:consultation, user: user) }
  let(:question) { create(:message, :from_ai, consultation: chat, choices: %w[不安 緊張]) }
  let(:client) { instance_double(Llm::OpenaiClient) }

  before do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
  end

  def answer(**params)
    post consultation_answers_path(chat), params: params
  end

  it "shows the latest options, saves one answer and feeds it into the next question" do
    question
    get consultation_path(chat)
    expect(response.body).to include("不安", "緊張")
    expect(client).to receive(:generate).once do |input:, **|
      expect(JSON.parse(input.last[:content])["history"].last["content"]).to eq("緊張")
      text = { question: "いつですか？", example: "昨日", choices: %w[朝 夜] }.to_json
      { "status" => "completed", "output" => [
        { "type" => "message", "role" => "assistant", "content" => [ { "type" => "output_text", "text" => text } ] }
      ] }
    end
    answer(turn: question.id, choice: "緊張")
    expect(chat.messages.answer.sole).to be_choice
    expect(chat.messages.last.choices).to eq(%w[朝 夜])
    answer(turn: question.id, choice: "不安")
    expect(response).to have_http_status(:conflict)
  end

  it "rejects tampering, missing values and nested values without generation" do
    question
    [ "その他", nil, [ "緊張" ] ].each do |choice|
      expect { answer(turn: question.id, choice: choice) }.not_to change(Message, :count)
      expect(response).to have_http_status(422)
    end
  end

  it "keeps the answer on upstream failure and refuses replay" do
    expect(client).to receive(:generate).once.and_raise(Llm::OpenaiClient::RequestError)
    2.times { answer(turn: question.id, choice: "不安") }
    expect(chat.messages.answer.sole.content).to eq("不安")
    expect(response).to have_http_status(:conflict)
  end

  it "blocks foreign and closed consultations" do
    post consultation_answers_path(create(:consultation)), params: { turn: 0, choice: "不安" }
    expect(response).to have_http_status(:not_found)
    question
    chat.update!(status: :ended, ended_at: Time.current)
    answer(turn: question.id, choice: "不安")
    expect(response).to have_http_status(:conflict)
    expect(chat.messages.answer).to be_empty
  end

  it "accepts an initial concern and forwards trimmed free text" do
    get consultation_path(chat)
    expect(response.body).to include("自分の言葉で伝える")
    expect(client).to receive(:generate) do |input:, **|
      expect(JSON.parse(input.last[:content])["history"].first["content"]).to eq("仕事が心配")
      raise Llm::OpenaiClient::RequestError
    end
    answer(turn: 0, content: " 仕事が心配 ")
    expect(chat.messages.sole).to be_free_text
    expect(response).to redirect_to(chat)
  end

  it "allows a free answer outside the offered options" do
    allow(client).to receive(:generate).and_raise(Llm::OpenaiClient::RequestError)
    answer(turn: question.id, content: "よく分からない")
    expect(chat.messages.answer.sole.content).to eq("よく分からない")
    answer(turn: chat.messages.last.id, content: "再送")
    expect(response).to have_http_status(:conflict)
  end

  it "rejects blank, malformed and mixed answers" do
    question
    [ "", "　 \n", [ "内容" ], "a\0b" ].each do |content|
      answer(turn: question.id, content: content)
      expect(response).to have_http_status(422)
    end
    answer(turn: question.id, content: "混在", choice: "緊張")
    expect(response).to have_http_status(422)
    expect(chat.messages.answer).to be_empty
  end
end
