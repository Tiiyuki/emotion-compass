require "rails_helper"

RSpec.describe "Reflection", type: :system do
  def result(**payload)
    { "status" => "completed", "output" => [
      { "type" => "message", "role" => "assistant", "content" => [
        { "type" => "output_text", "text" => payload.to_json }
      ] }
    ] }
  end

  [ [ 390, 844 ], [ 1280, 900 ] ].each do |width, height|
    it "reviews and corrects a proposal at #{width}px" do
      driven_by :selenium, using: :headless_chrome, screen_size: [ width, height ] do |options|
        options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
        options.add_argument("--no-sandbox")
        options.add_argument("--disable-dev-shm-usage")
      end
      page.driver.browser.manage.window.resize_to(width, height)
      user = create(:user)
      chat = create(:consultation, user: user)
      create(:message, :from_user, consultation: chat, content: "仕事で焦ってしまう")
      client = instance_double(Llm::OpenaiClient)
      allow(Llm::OpenaiClient).to receive(:new).and_return(client)
      expect(client).to receive(:generate).twice.and_return(
        result(factor: "失敗への不安"),
        result(suggestions: [
          { category: "emotional", title: "ひと息つく", content: "窓の外を眺める" },
          { category: "problem", title: "予定の整理", content: "優先順位を書き出す" }
        ])
      )
      visit new_user_session_path
      fill_in "メールアドレス", with: user.email
      fill_in "パスワード", with: user.password
      click_button "ログイン"
      expect(page).to have_current_path(dashboard_path)
      visit consultation_path(chat)
      click_button "悩みの背景を一緒に考える"
      expect(page).to have_content("失敗への不安")
      click_button "納得できる"
      click_button "対処方法を提案してもらう"
      expect(page).to have_css(".coping-option", count: 2)
      expect(page.evaluate_script("window.innerWidth")).to eq(width)
      expect(page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth")).to be(true)
      page.scroll_to(find(".coping-option", match: :first), align: :top)
      page.save_screenshot(Rails.root.join("tmp/reflection-#{width}.png"))
      fill_in "この仮説で違うと感じるところ", with: "時間の問題です"
      click_button "訂正を伝える"
      expect(page).to have_content("この提案は選択できません")
      expect(page).to have_no_button("試してみたい")
      expect(page).to have_no_button("別の方法がいい")
      expect(page).to have_no_button("今は考えたくない")
      page.scroll_to(find("strong", text: "この提案は選択できません"), align: :top)
      page.save_screenshot(Rails.root.join("tmp/invalidated-#{width}.png"))
      expect(page).to have_button("悩みの背景を一緒に考える")
    end
  end
end
