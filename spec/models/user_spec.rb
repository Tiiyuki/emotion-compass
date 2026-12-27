require 'rails_helper'

RSpec.describe User, type: :model do
  describe "validations" do
    it "saves a user with valid attributes" do
      user = build(:user)

      expect { user.save }.to change(User, :count).by(1)
      expect(user).to be_persisted
    end

    it "rejects a blank email address" do
      user = build(:user, email: "")

      expect(user).not_to be_valid
      expect(user.errors.of_kind?(:email, :blank)).to be true
    end

    it "rejects an invalid email address" do
      user = build(:user, email: "invalid-email")

      expect(user).not_to be_valid
      expect(user.errors.of_kind?(:email, :invalid)).to be true
    end

    it "rejects a blank password" do
      user = build(:user, password: "", password_confirmation: "")

      expect(user).not_to be_valid
      expect(user.errors.of_kind?(:password, :blank)).to be true
    end

    it "rejects a password shorter than the minimum length" do
      user = build(:user, password: "12345", password_confirmation: "12345")

      expect(user).not_to be_valid
      expect(user.errors.of_kind?(:password, :too_short)).to be true
    end

    it "rejects a password confirmation that does not match" do
      user = build(:user, password_confirmation: "Different123")

      expect(user).not_to be_valid
      expect(user.errors.of_kind?(:password_confirmation, :confirmation)).to be true
    end

    it "rejects a duplicate email address" do
      existing_user = create(:user)
      duplicate_user = build(:user, email: existing_user.email)

      expect(duplicate_user).not_to be_valid
      expect(duplicate_user.errors.of_kind?(:email, :taken)).to be true
    end
  end
end
