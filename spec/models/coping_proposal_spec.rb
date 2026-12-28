require "rails_helper"

RSpec.describe CopingProposal, type: :model do
  let(:hypothesis) { create(:hypothesis, feedback: :accepted) }
  let(:attributes) { { title: "深呼吸", content: "ゆっくり息を吐く", category: :emotional } }

  def proposal(count: 2, response: :pending, selected: 0)
    record = described_class.new(hypothesis: hypothesis, response: response)
    count.times { |i| record.coping_suggestions.build(attributes.merge(selected: i < selected)) }
    record
  end

  it "defaults to pending with unselected candidates in id order" do
    record = described_class.new(hypothesis: hypothesis)
    3.times { record.coping_suggestions.build(attributes) }
    record.save!
    expect(record.reload).to be_response_pending
    expect(record.coping_suggestions.map(&:selected)).to eq([ false, false, false ])
    expect(record.coping_suggestions.ids).to eq(record.coping_suggestions.ids.sort)
    expect(record.coping_suggestions.build(attributes)).not_to be_valid
  end

  it "requires acceptance when proposing" do
    %i[ pending disagreed unsure ].each do |feedback|
      hypothesis.update!(feedback: feedback)
      expect(proposal).not_to be_valid
    end
  end

  it "requires two or three candidates with a title, content and category" do
    [ 0, 1, 4 ].each { |size| expect(proposal(count: size)).not_to be_valid }
    record = proposal
    candidate = record.coping_suggestions.first
    candidate.assign_attributes(title: "", content: "", category: 9, selected: nil)
    expect(record).not_to be_valid
    expect(candidate.errors.attribute_names).to include(:title, :content, :category, :selected)
  end

  it "requires exactly one selection for try and none for other responses" do
    expect(proposal(response: :try)).not_to be_valid
    expect(proposal(response: :try, selected: 2)).not_to be_valid
    expect(proposal(response: 9)).not_to be_valid
    %i[ pending another defer invalidated ].each do |response|
      expect(proposal(response: response, selected: 1)).not_to be_valid
      expect(proposal(response: response)).to be_valid
    end
  end

  it "preserves answered proposals and allows a new pending one" do
    record = proposal
    record.save!
    expect(proposal).not_to be_valid
    record.response = :try
    record.coping_suggestions.first.selected = true
    record.save!
    expect(record.reload.coping_suggestions.where(selected: true).count).to eq(1)
    expect(record.coping_suggestions.first.update(selected: false)).to be(false)
    proposal.save!
    expect(hypothesis.coping_proposals.reload.map(&:response)).to contain_exactly("try", "pending")
  end

  describe "database constraints" do
    it "rejects duplicate pending proposals even without validations" do
      proposal.save!
      expect { described_class.insert_all!([ { hypothesis_id: hypothesis.id } ]) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects two selected candidates for one proposal" do
      record = proposal(response: :try, selected: 1)
      record.save!
      expect { record.coping_suggestions.update_all(selected: true) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects unknown response values" do
      expect do
        described_class.insert_all!([ { hypothesis_id: hypothesis.id, response: 5 } ])
      end.to raise_error(ActiveRecord::StatementInvalid, /check_coping_proposals_response/)
    end

    it "rejects unknown categories" do
      record = proposal
      record.save!
      expect do
        record.coping_suggestions.update_all(category: 2)
      end.to raise_error(ActiveRecord::StatementInvalid, /check_coping_suggestions_category/)
    end
  end
end
