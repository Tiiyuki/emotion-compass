require "rails_helper"

RSpec.describe "Question generation", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ] do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  it "disables the button while generating and displays the question" do
    user = create(:user)
    chat = create(:consultation, user: user)
    release = Queue.new
    client = instance_double(Llm::OpenaiClient)
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
    allow(client).to receive(:generate) do
      release.pop(timeout: 8)
      text = { question: "何がありましたか？", example: "仕事が忙しい", choices: %w[仕事 家庭] }.to_json
      { "status" => "completed", "output" => [
        { "type" => "message", "role" => "assistant", "content" => [ { "type" => "output_text", "text" => text } ] }
      ] }
    end
    visit new_user_session_path
    fill_in "メールアドレス", with: user.email
    fill_in "パスワード", with: user.password
    click_button "ログイン"
    expect(page).to have_current_path(dashboard_path)
    visit consultation_path(chat)
    click_button "質問を生成する"
    begin
      expect(page).to have_button("質問を生成中…", disabled: true)
      page.save_screenshot(Rails.root.join("tmp/waiting.png"))
    ensure
      release << true
    end
    expect(page).to have_content("仕事が忙しい")
    expect(page).to have_button("質問を言い換える")
    page.save_screenshot(Rails.root.join("tmp/question.png"))
  end
end
