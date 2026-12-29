require "rails_helper"

RSpec.describe Consultation, type: :model do
  describe "validations" do
    it "creates an in-progress consultation without an end time by default" do
      consultation = create(:consultation)

      expect(consultation).to be_in_progress
      expect(consultation.ended_at).to be_nil
    end

    it "rejects a missing status" do
      consultation = build(:consultation, status: nil)

      expect(consultation).not_to be_valid
      expect(consultation.errors.of_kind?(:status, :blank)).to be true
    end

    it "rejects a consultation without a user" do
      consultation = build(:consultation, user: nil)

      expect(consultation).not_to be_valid
      expect(consultation.errors.of_kind?(:user, :blank)).to be true
    end

    it "allows an ended consultation with an end time" do
      consultation = build(:consultation, :ended, ended_at: Time.current)

      expect(consultation).to be_valid
    end

    it "rejects an in-progress consultation with an end time" do
      consultation = build(:consultation, ended_at: Time.current)

      expect(consultation).not_to be_valid
      expect(consultation.errors.of_kind?(:ended_at, :invalid)).to be true
    end

    it "rejects an ended consultation without an end time" do
      consultation = build(:consultation, :ended)

      expect(consultation).not_to be_valid
      expect(consultation.errors.of_kind?(:ended_at, :blank)).to be true
    end

    it "rejects a second in-progress consultation for the same user" do
      existing_consultation = create(:consultation)
      duplicate_consultation = build(:consultation, user: existing_consultation.user)

      expect(duplicate_consultation).not_to be_valid
      expect(duplicate_consultation.errors[:base]).to include("進行中の相談は1件までです。")
    end

    it "allows another in-progress consultation after the previous one ends" do
      previous_consultation = create(:consultation)
      previous_consultation.update!(status: :ended, ended_at: Time.current)
      next_consultation = build(:consultation, user: previous_consultation.user)

      expect(next_consultation).to be_valid
    end
  end

  describe "database constraints" do
    it "prevents a second in-progress consultation even when validations are bypassed" do
      user = create(:user)
      create(:consultation, user: user)
      now = Time.current

      expect do
        described_class.insert_all!([
          { user_id: user.id, status: described_class.statuses[:in_progress], created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "prevents an end time on an in-progress consultation at the database level" do
      user = create(:user)
      now = Time.current

      expect do
        described_class.insert_all!([
          { user_id: user.id, status: described_class.statuses[:in_progress], ended_at: now, created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "requires an end time for an ended consultation at the database level" do
      user = create(:user)
      now = Time.current

      expect do
        described_class.insert_all!([
          { user_id: user.id, status: described_class.statuses[:ended], created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "rejects a status outside the defined states at the database level" do
      user = create(:user)
      now = Time.current

      expect do
        described_class.insert_all!([
          { user_id: user.id, status: 2, created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "rejects a user id that does not exist at the database level" do
      now = Time.current

      expect do
        described_class.insert_all!([
          { user_id: -1, status: described_class.statuses[:in_progress], created_at: now, updated_at: now }
        ])
      end.to raise_error(ActiveRecord::InvalidForeignKey)
    end
  end
end
