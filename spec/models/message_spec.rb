require "rails_helper"

RSpec.describe Message, type: :model do
  let(:consultation) { create(:consultation) }
  let(:other_consultation) { create(:consultation) }
  let(:hypothesis) { create(:hypothesis, consultation: consultation) }
  let(:proposal) do
    accepted = create(:hypothesis, feedback: :accepted, consultation: consultation)
    record = CopingProposal.new(hypothesis: accepted)
    2.times { |i| record.coping_suggestions.build(title: "候補#{i}", content: "内容#{i}", category: :emotional) }
    record.tap(&:save!)
  end
  let(:base) { { consultation: consultation, role: :assistant, content: "質問です", message_type: :question } }

  it "requires corrections to reference a hypothesis from the same consultation" do
    correction = build(:message, :from_user, consultation: consultation, message_type: :correction)
    expect(correction).not_to be_valid
    correction.hypothesis = create(:hypothesis, consultation: other_consultation)
    expect(correction).not_to be_valid
    correction.hypothesis = hypothesis
    expect(correction).to be_valid
  end

  it "stores enums, optional fields and choices in chronological id order" do
    first = described_class.create!(base.merge(choices: [ "はい", "いいえ" ]))
    second = described_class.create!(consultation: consultation, role: :user, content: "自由入力", input_type: :free_text, message_type: :answer)
    expect(described_class.where(consultation: consultation).order(:created_at, :id)).to eq([ first, second ])
    expect(first.reload.choices).to eq([ "はい", "いいえ" ])
    expect(described_class.roles).to eq("user" => 0, "assistant" => 1)
    expect(described_class.input_types).to eq("choice" => 0, "free_text" => 1)
  end

  it "validates choice arrays and answer against the latest offered question" do
    question = described_class.create!(base.merge(choices: [ "はい", "いいえ" ]))
    answer = described_class.new(consultation: consultation, role: :user, input_type: :choice, message_type: :answer, content: "はい")
    expect(answer).to be_valid
    answer.content = "後で"
    expect(answer).not_to be_valid
    expect(answer.errors[:content]).not_to be_empty
    [ [ "a" ], [ "a", "b", "c", "d", "e" ], [ "a", "a" ], [ " ", "b" ], [ "x" * 51, "b" ] ].each do |choices|
      expect(described_class.new(base.merge(choices: choices))).not_to be_valid
    end
    expect(described_class.new(base.merge(choices: [ "a", 1 ]))).not_to be_valid
    expect(question.choices).to eq([ "はい", "いいえ" ])
  end

  it "requires the correct related records and same consultation" do
    expect(described_class.new(consultation: consultation, role: :assistant, content: "h", message_type: :hypothesis, hypothesis: hypothesis)).to be_valid
    expect(described_class.new(consultation: other_consultation, role: :assistant, content: "h", message_type: :hypothesis, hypothesis: hypothesis)).not_to be_valid
    expect(described_class.new(consultation: consultation, role: :assistant, content: "p", message_type: :coping_proposal, coping_proposal: proposal)).to be_valid
    expect(described_class.new(consultation: other_consultation, role: :assistant, content: "p", message_type: :coping_proposal, coping_proposal: proposal)).not_to be_valid
    expect(described_class.new(base.merge(hypothesis: hypothesis, coping_proposal: proposal))).not_to be_valid
    expect(described_class.new(consultation: consultation, role: :assistant, content: "missing", message_type: :hypothesis)).not_to be_valid
  end

  it "rejects mismatched roles, input types and message kinds" do
    expect(described_class.new(consultation: consultation, role: :assistant, input_type: :choice, content: "x", message_type: :question)).not_to be_valid
    expect(described_class.new(consultation: consultation, role: :user, input_type: nil, content: "x", message_type: :answer)).not_to be_valid
    expect(described_class.new(consultation: consultation, role: :assistant, content: "x", message_type: :answer)).not_to be_valid
    expect(described_class.new(consultation: consultation, role: :user, input_type: :free_text, content: "x", message_type: :question)).not_to be_valid
  end

  it "checks choices on the latest question with timestamp and id ordering within the consultation" do
    same_time = Time.zone.parse("2026-12-28 12:00:00")
    first = described_class.create!(base.merge(content: "最初", choices: [ "旧A", "旧B" ], created_at: same_time))
    latest = described_class.create!(base.merge(content: "次", choices: [ "新A", "新B" ], created_at: same_time))
    expect(latest.id).to be > first.id

    answer = described_class.new(consultation: consultation, role: :user, input_type: :choice, message_type: :answer, content: "新A")
    expect(answer).to be_valid
    answer.content = "旧A"
    expect(answer).not_to be_valid

    another = create(:consultation)
    described_class.create!(base.merge(consultation: another, choices: [ "他A", "他B" ], created_at: same_time + 1.second))
    answer.content = "他A"
    expect(answer).not_to be_valid
  end

  describe "database constraints" do
    it "enforces enum checks and rejects empty content" do
      now = Time.current
      invalid_rows = [
        { role: 2, content: "x", message_type: 0 },
        { role: 1, content: "x", message_type: 8 },
        { role: 1, input_type: 2, content: "x", message_type: 0 },
        { role: 1, input_type: 0, content: "x", message_type: 0 },
        { role: 1, content: "", message_type: 0 },
        { role: 0, input_type: 1, content: "x", message_type: 0 }
      ]
      invalid_rows.each do |attributes|
        expect do
          ActiveRecord::Base.transaction(requires_new: true) do
            Message.insert_all!([ attributes.merge(consultation_id: consultation.id, created_at: now, updated_at: now) ])
          end
        end.to raise_error(ActiveRecord::StatementInvalid)
      end
    end

    it "enforces choices shape, elements and message type" do
      now = Time.current
      [ "{}", "[1,2]", '["","b"]', '["a","b","c","d","e"]' ].each do |json|
        expect do
          ActiveRecord::Base.transaction(requires_new: true) do
            ActiveRecord::Base.connection.execute("INSERT INTO messages (consultation_id, role, content, message_type, choices, created_at, updated_at) VALUES (#{consultation.id}, 1, 'x', 0, '#{json}'::jsonb, '#{now.to_fs(:db)}', '#{now.to_fs(:db)}')")
          end
        end.to raise_error(ActiveRecord::StatementInvalid)
      end
      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          Message.insert_all!([ { consultation_id: consultation.id, role: 1, content: "x", message_type: 1, choices: [ "a", "b" ], created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "enforces required associations and one hypothesis message" do
      now = Time.current
      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          Message.insert_all!([ { consultation_id: consultation.id, role: 1, content: "x", message_type: 2, created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::StatementInvalid)
      described_class.create!(consultation: consultation, hypothesis: hypothesis, role: :assistant, content: "仮説", message_type: :hypothesis)
      expect do
        ActiveRecord::Base.transaction(requires_new: true) do
          described_class.insert_all!([ { consultation_id: consultation.id, hypothesis_id: hypothesis.id, role: 1, content: "仮説2", message_type: 2, created_at: now, updated_at: now } ])
        end
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
