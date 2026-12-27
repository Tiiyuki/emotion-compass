FactoryBot.define do
  factory :consultation do
    association :user
    status { :in_progress }

    trait :ended do
      status { :ended }
    end
  end
end
