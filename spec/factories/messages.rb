FactoryBot.define do
  factory :message do
    association :consultation

    trait :from_user do
      role { :user }
      content { "利用者が確認した事実です。" }
      input_type { :free_text }
      message_type { :answer }
    end

    trait :from_ai do
      role { :assistant }
      content { "確認したいことがあります。" }
      input_type { nil }
      message_type { :question }
    end
  end
end
