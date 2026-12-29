require "rails_helper"

RSpec.describe "Question locking", type: :request do
  def sign_in_for_questions(user)
    post user_session_path, params: { user: { email: user.email, password: user.password } }
  end

  def ask(chat)
    post consultation_questions_path(chat), params: { turn: 0 }
  end

  it "maps a simulated lock failure to 409 before constructing the client" do
    chat = create(:consultation)
    sign_in_for_questions(chat.user)
    allow_any_instance_of(Consultation).to receive(:with_lock)
      .with("FOR UPDATE NOWAIT").and_raise(ActiveRecord::LockWaitTimeout)
    expect(Llm::OpenaiClient).not_to receive(:new)

    expect { ask(chat) }.not_to change(chat.messages, :count)
    expect(response).to have_http_status(:conflict)
  end

  context "with two PostgreSQL sessions" do
    # The second session must see the rows created by this example.
    self.use_transactional_tests = false

    before do
      @pool = Consultation.connection_pool
      @other = @pool.checkout
      @pool.with_connection do |primary|
        expect(@other.select_value("SELECT current_database()")).to eq(primary.select_value("SELECT current_database()"))
        expect(@other.select_value("SELECT pg_backend_pid()")).not_to eq(primary.select_value("SELECT pg_backend_pid()"))
      end
      @user = create(:user, email: "locking-#{SecureRandom.uuid}@example.com")
      @chat = create(:consultation, user: @user)
      sign_in_for_questions(@user)
    end

    after do
      @pool.checkin(@other) if @other
      @chat&.destroy!
      @user&.destroy!
    end

    def lock_chat
      @other.select_value("SELECT id FROM consultations WHERE id = #{@other.quote(@chat.id)} FOR UPDATE NOWAIT")
    end

    it "rejects a real row conflict without sending a request or writing a message" do
      expect(Llm::OpenaiClient).not_to receive(:new)
      @other.transaction do
        expect(lock_chat).to eq(@chat.id)
        ask(@chat)
        expect(response).to have_http_status(:conflict)
      end
      expect(@chat.messages).to be_empty
    end

    it "holds the row during generation and releases it after a handled upstream failure" do
      client = instance_double(Llm::OpenaiClient)
      allow(Llm::OpenaiClient).to receive(:new).and_return(client)
      expect(client).to receive(:generate).once do
        expect { lock_chat }.to raise_error(ActiveRecord::LockWaitTimeout)
        raise Llm::OpenaiClient::RequestError
      end

      ask(@chat)
      expect(response).to redirect_to(@chat)
      expect(flash[:alert]).to be_present
      expect(@chat.messages).to be_empty
      expect(lock_chat).to eq(@chat.id)
    end
  end
end
