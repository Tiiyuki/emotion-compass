require "rails_helper"

RSpec.describe "Consultations", type: :request do
  let(:user) { create(:user) }

  it "requires authentication for both actions" do
    expect { post consultations_path }.not_to change(Consultation, :count)
    expect(response).to redirect_to(new_user_session_path)
    get consultation_path(1)
    expect(response).to redirect_to(new_user_session_path)
  end

  context "when signed in" do
    before { post user_session_path, params: { user: { email: user.email, password: user.password } } }

    it "starts after an ended session and resumes the same active consultation" do
      create(:consultation, :ended, user: user, ended_at: Time.current)
      other = create(:consultation)
      expect { post consultations_path, params: { user_id: other.user_id } }.to change(Consultation, :count).by(1)
      active = user.consultations.in_progress.sole
      expect(response).to redirect_to(consultation_path(active))
      expect { post consultations_path }.not_to change(Consultation, :count)
      expect(response).to redirect_to(consultation_path(active))
    end

    it "does not expose another user's consultation" do
      get consultation_path(create(:consultation))
      expect(response).to have_http_status(:not_found)
    end
  end
end
