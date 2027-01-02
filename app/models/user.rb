class User < ApplicationRecord
  has_many :consultations

  devise :database_authenticatable, :registerable, :validatable

  def withdraw(password)
    return false unless password.is_a?(String) && password.present?

    with_lock do
      next false unless valid_password?(password)

      consultations.lock.find_each do |chat|
        ConfirmedFact.where(message_id: chat.messages.select(:id)).delete_all
        Message.where(consultation_id: chat.id).delete_all
        proposals = CopingProposal.where(hypothesis_id: chat.hypotheses.select(:id))
        CopingSuggestion.where(coping_proposal_id: proposals.select(:id)).delete_all
        proposals.delete_all
        Hypothesis.where(consultation_id: chat.id).delete_all
        chat.destroy!
      end
      destroy!
    end
  end
end
