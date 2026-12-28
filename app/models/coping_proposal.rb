class CopingProposal < ApplicationRecord
  belongs_to :hypothesis
  has_many :messages
  has_many :coping_suggestions, -> { order(:id) }, inverse_of: :coping_proposal, autosave: true

  # try は Active Support のメソッドと重なるため接頭辞を付ける。
  enum :response, { pending: 0, try: 1, another: 2, defer: 3, invalidated: 4 }, prefix: true, validate: true

  validates :hypothesis_id, uniqueness: { conditions: -> { where(response: :pending) } }, if: :response_pending?
  validates :coping_suggestions, length: { in: 2..3 }
  validate :accepted_hypothesis, on: :create
  validate :selection_matches_response

  private

  def accepted_hypothesis
    errors.add(:hypothesis, "は納得済みの仮説を指定してください。") unless hypothesis&.accepted?
  end

  def selection_matches_response
    expected = response_try? ? 1 : 0
    selected = coping_suggestions.reject(&:marked_for_destruction?).count(&:selected?)
    errors.add(:coping_suggestions, "の選択数が回答と一致しません。") unless selected == expected
  end
end
