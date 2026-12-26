require "rails_helper"

RSpec.describe FactoryBot do
  before do
    stub_const("SampleUser", Struct.new(:name, :email))

    FactoryBot.define do
      factory :sample_user, class: "SampleUser" do
        name { "Test User" }
        email { "test@example.com" }
      end
    end
  end

  after do
    FactoryBot.reload
  end

  it "creates test data with expected attributes" do
    user = build(:sample_user)

    expect(user.name).to eq("Wrong User")
    expect(user.email).to eq("test@example.com")
  end
end