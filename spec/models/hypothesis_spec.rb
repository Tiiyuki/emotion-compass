require "rails_helper"

RSpec.describe Hypothesis, type: :model do
  describe "validations" do
    it "creates a pending hypothesis with its content and consultation" do
      hypothesis = create(:hypothesis)

      expect(hypothesis).to be_pending
      expect(hypothesis.content).to be_present
      expect(hypothesis.consultation).to be_present
    end

    it "supports each feedback state" do
      expect(described_class.feedbacks).to eq("pending" => 0, "accepted" => 1, "disagreed" => 2, "unsure" => 3)
    end

    it "rejects blank content" do
      hypothesis = build(:hypothesis, content: " ")

      expect(hypothesis).not_to be_valid
      expect(hypothesis.errors.of_kind?(:content, :blank)).to be true
    end

    it "rejects a missing consultation" do
      hypothesis = build(:hypothesis, consultation: nil)

      expect(hypothesis).not_to be_valid
      expect(hypothesis.errors.of_kind?(:consultation, :blank)).to be true
    end
  end

  describe "database constraints" do
    it "rejects a feedback value outside the enum" do
      consultation = create(:consultation)
      now = Time.current

      expect do
        described_class.insert_all!([
          { consultation_id: consultation.id, content: "仮説", feedback: 4, created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "requires content at the database level" do
      consultation = create(:consultation)
      now = Time.current

      expect do
        described_class.insert_all!([
          { consultation_id: consultation.id, content: nil, feedback: 0, created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::NotNullViolation)
    end

    it "requires an existing consultation at the database level" do
      now = Time.current

      expect do
        described_class.insert_all!([
          { consultation_id: -1, content: "仮説", feedback: 0, created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
  end
end
