FactoryBot.define do
  factory :user do
    sequence(:email) { |n| "user#{n}@example.com" }
    password { "Test1234" }
    password_confirmation { password }
  end
end
