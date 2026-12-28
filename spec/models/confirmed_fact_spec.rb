require "rails_helper"

RSpec.describe ConfirmedFact, type: :model do
  let(:consultation) { create(:consultation) }
  let(:other_consultation) { create(:consultation) }
  let(:user_message) { create(:message, :from_user, consultation:) }

  it "registers an explicitly confirmed fact from a user message in the consultation" do
    fact = described_class.register_for(consultation:, content: "確認した内容", message: user_message)

    expect(fact).to be_persisted
    expect(fact.message).to eq(user_message)
    expect(fact.content).to eq("確認した内容")
  end

  it "requires content, a message, and consultation context when registering" do
    expect(described_class.new(content: "内容", message: user_message)).not_to be_valid
    expect(described_class.register_for(consultation:, content: " ", message: user_message)).not_to be_persisted
    expect(described_class.register_for(consultation:, content: "内容", message: nil)).not_to be_persisted
  end

  it "rejects an AI message as the source" do
    ai_message = create(:message, :from_ai, consultation:)

    fact = described_class.register_for(consultation:, content: "確認した内容", message: ai_message)

    expect(fact).not_to be_persisted
    expect(fact.errors[:message]).not_to be_empty
  end

  it "rejects a source message from another consultation" do
    fact = described_class.register_for(consultation:, content: "確認した内容", message: create(:message, :from_user, consultation: other_consultation))

    expect(fact).not_to be_persisted
    expect(fact.errors[:message]).not_to be_empty
  end

  it "updates the content and source together when correcting within the same consultation" do
    fact = described_class.register_for(consultation:, content: "訂正前", message: user_message)
    replacement_message = create(:message, :from_user, consultation:)

    fact.correct_for!(consultation:, content: "訂正後", message: replacement_message)

    expect(fact.reload).to have_attributes(content: "訂正後", message_id: replacement_message.id)
  end

  it "rejects changing the source to a message from another consultation" do
    fact = described_class.register_for(consultation:, content: "訂正前", message: user_message)

    expect do
      fact.correct_for!(consultation: other_consultation, content: "訂正後", message: create(:message, :from_user, consultation: other_consultation))
    end.to raise_error(ActiveRecord::RecordInvalid)

    expect(fact.reload).to have_attributes(content: "訂正前", message_id: user_message.id)
  end

  describe "database constraints" do
    it "requires content and message at the database level" do
      now = Time.current

      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          described_class.insert_all!([ { content: nil, message_id: user_message.id, created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::NotNullViolation)

      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          described_class.insert_all!([ { content: "内容", message_id: nil, created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::NotNullViolation)
    end

    it "requires an existing source message at the database level" do
      now = Time.current

      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          described_class.insert_all!([ { content: "内容", message_id: -1, created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
  end
end
