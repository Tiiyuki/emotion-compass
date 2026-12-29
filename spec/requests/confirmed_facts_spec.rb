require "rails_helper"

RSpec.describe "Fact confirmation", type: :request do
  let(:user) { create(:user) }
  let(:chat) { create(:consultation, user: user) }
  let!(:first) { create(:message, :from_user, consultation: chat, content: "月曜日") }
  let!(:second) { create(:message, :from_user, consultation: chat, content: "火曜日") }
  let!(:question) { create(:message, :from_ai, consultation: chat) }
  let(:params_for_fact) { { turn: question.id, message_id: first.id, confirm: "yes" } }

  before do
    post user_session_path, params: { user: { email: user.email, password: user.password } }
  end

  def confirm(**options)
    post consultation_confirmed_facts_path(chat), params: params_for_fact.merge(options)
  end

  def correct(fact, **options)
    patch consultation_confirmed_fact_path(chat, fact),
      params: params_for_fact.merge(previous_id: first.id, message_id: second.id).merge(options)
  end

  it "requires explicit confirmation and ignores submitted content" do
    get consultation_path(chat)
    expect(chat.confirmed_facts).to be_empty
    confirm(confirm: "no")
    expect(response).to have_http_status(422)
    expect { confirm(content: "推測") }.to change(ConfirmedFact, :count).by(1)
    expect(chat.confirmed_facts.sole.content).to eq("月曜日")
    confirm
    expect(response).to have_http_status(:conflict)
    get consultation_path(chat)
    expect(response.body).to include("この事実を訂正する")
  end

  it "rejects AI and unrelated sources" do
    [ question.id, create(:message, :from_user).id, [ first.id ] ].each do |id|
      expect { confirm(message_id: id) }.not_to change(ConfirmedFact, :count)
      expect(response).to have_http_status(422)
    end
  end

  it "replaces both fields and sends only current facts to the next prompt" do
    confirm
    fact = chat.confirmed_facts.sole
    correct(fact)
    expect(fact.reload).to have_attributes(content: "火曜日", message_id: second.id)
    client = instance_double(Llm::OpenaiClient)
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
    expect(client).to receive(:generate) do |input:, **|
      expect(JSON.parse(input.last[:content])["confirmed_facts"]).to eq(
        [ { "message_id" => second.id, "content" => "火曜日" } ]
      )
      raise Llm::OpenaiClient::RequestError
    end
    post consultation_questions_path(chat), params: { turn: question.id }
  end

  it "keeps both fields intact on invalid or stale corrections" do
    confirm
    fact = chat.confirmed_facts.sole
    correct(fact, message_id: question.id)
    expect(response).to have_http_status(422)
    correct(fact, previous_id: second.id)
    expect(response).to have_http_status(:conflict)
    expect(fact.reload).to have_attributes(message_id: first.id, content: "月曜日")
  end

  it "cannot change a foreign fact" do
    foreign = create(:message, :from_user)
    fact = ConfirmedFact.register_for(consultation: foreign.consultation, message: foreign, content: foreign.content)
    correct(fact)
    expect(response).to have_http_status(:not_found)
    expect(fact.reload.message).to eq(foreign)
  end
end
