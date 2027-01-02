class Hypothesis < ApplicationRecord
  belongs_to :consultation
  has_many :coping_proposals
  has_many :messages

  RATINGS = { "accepted" => "納得できる", "disagreed" => "少し違う", "unsure" => "分からない" }.freeze

  enum :feedback, { pending: 0, accepted: 1, disagreed: 2, unsure: 3 }, default: :pending

  validates :content, presence: true
  validates :feedback, presence: true
end
