FactoryBot.define do
  factory :hypothesis do
    association :consultation
    content { "自分の考えをうまく伝えられない不安があるのかもしれません。" }
    feedback { :pending }
  end
end
