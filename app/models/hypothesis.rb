class Hypothesis < ApplicationRecord
  belongs_to :consultation

  enum :feedback, { pending: 0, accepted: 1, disagreed: 2, unsure: 3 }, default: :pending

  validates :content, presence: true
  validates :feedback, presence: true
end
