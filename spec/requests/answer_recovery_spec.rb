require "rails_helper"

RSpec.describe "Answer recovery after invalid AI output", type: :request do
  let(:user) { create(:user) }
  let(:chat) { create(:consultation, user: user) }
  let(:question) { create(:message, :from_ai, consultation: chat, choices: %w[不安 緊張]) }
  let(:client) { instance_double(Llm::OpenaiClient) }

  before do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
  end

  def ai_response(**overrides)
    payload = { question: "いつ感じましたか？", example: "昨日の朝", choices: %w[昨日 今日] }.merge(overrides)
    { "status" => "completed", "output" => [
      { "type" => "message", "role" => "assistant", "content" => [
        { "type" => "output_text", "text" => payload.to_json }
      ] }
    ] }
  end

  { choice: { choice: "緊張" }, free_text: { content: "仕事が気になる" } }.each do |type, fields|
    { question: "い\u0000つ？", example: "昨\u0000日", choices: [ "昨日", "今\u0000日" ] }.each do |field, invalid|
      it "preserves one #{type} answer and retries only generation after a NUL in #{field}" do
        expect(client).to receive(:generate).once.ordered.and_return(ai_response(field => invalid))
        post consultation_answers_path(chat), params: fields.merge(turn: question.id)

        expect(response).to have_http_status(:see_other)
        expect(response).to redirect_to(chat)
        expect(flash[:alert]).to include("質問を生成できませんでした")
        answer = chat.messages.user.answer.sole
        expect(answer).to have_attributes(input_type: type.to_s, content: fields.values.first)
        expect(chat.messages.ids).to eq([ question.id, answer.id ])

        follow_redirect!
        expect(response.body).to include("質問を生成する", answer.content)
        expect(client).to receive(:generate).once.ordered do |input:, **|
          history = JSON.parse(input.last[:content]).fetch("history")
          expect(history.pluck("id")).to eq([ question.id, answer.id ])
          expect(history.last.fetch("content")).to eq(answer.content)
          ai_response
        end
        post consultation_questions_path(chat), params: { turn: answer.id }

        expect(response).to redirect_to(chat)
        expect(flash[:alert]).to be_nil
        generated = chat.messages.last
        expect(generated).to be_question
        expect(generated.content).to include("いつ感じましたか？")
        expect(chat.messages.ids).to eq([ question.id, answer.id, generated.id ])
        expect(chat.messages.user.answer.sole).to eq(answer)

        post consultation_questions_path(chat), params: { turn: answer.id }
        expect(response).to have_http_status(:conflict)
        expect(chat.messages.ids).to eq([ question.id, answer.id, generated.id ])
      end
    end
  end
end
