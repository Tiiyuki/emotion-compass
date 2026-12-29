class Consultation < ApplicationRecord
  belongs_to :user
  has_many :hypotheses
  has_many :messages, -> { order(:created_at, :id) }

  has_many :confirmed_facts, through: :messages

  enum :status, { in_progress: 0, ended: 1 }, default: :in_progress

  validates :status, presence: true

  validate :ended_at_matches_status
  validate :only_one_in_progress_per_user, if: :in_progress?

  private

  def ended_at_matches_status
    if in_progress? && ended_at.present?
      errors.add(:ended_at, :invalid)
    elsif ended? && ended_at.blank?
      errors.add(:ended_at, :blank)
    end
  end

  def only_one_in_progress_per_user
    return if user.nil?
    return unless user.consultations.in_progress.where.not(id: id).exists?

    errors.add(:base, "進行中の相談は1件までです。")
  end
end
