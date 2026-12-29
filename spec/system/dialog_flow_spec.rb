require "rails_helper"

RSpec.describe "Dialog flow", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ] do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  it "answers, confirms, corrects, cancels and finally ends" do
    user = create(:user)
    chat = create(:consultation, user: user)
    client = instance_double(Llm::OpenaiClient)
    allow(Llm::OpenaiClient).to receive(:new).and_return(client)
    @generation_count = 0
    expect(client).to receive(:generate).twice do
      @generation_count += 1
      text = { question: "どんな気持ちですか？", example: "落ち着かない", choices: %w[不安 緊張] }.to_json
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
    submit_first_answer(chat)
    click_button "この回答を事実として確認"
    expect(page).to have_content("確認済みの事実")
    click_button "緊張"
    expect(page).to have_css(".message-user", count: 2)
    find("summary").click
    find("label", text: "緊張").click
    click_button "選んだ回答で訂正を確定"
    expect(page).to have_css("section p", text: "緊張")
    expect(chat.confirmed_facts.sole.message.content).to eq("緊張")
    page.save_screenshot(Rails.root.join("tmp/flow/chat.png"))
    click_button "相談を終了", exact: true
    expect(page).to have_content("相談を終了しますか？")
    page.save_screenshot(Rails.root.join("tmp/flow/ending.png"))
    click_button "相談を続ける"
    expect(page).to have_no_css("dialog[open]")
    expect(chat.reload).to be_in_progress
    expect(chat.ended_at).to be_nil
    click_button "相談を終了", exact: true
    click_button "相談を終了する"
    expect(page).to have_current_path(dashboard_path)
    expect(chat.reload).to be_ended
  end

  def submit_first_answer(chat)
    caps = page.driver.browser.capabilities
    driver = caps["chrome"]&.dig("chromedriverVersion")&.split&.first
    warn "Dialog flow: Chrome=#{caps.browser_version} ChromeDriver=#{driver}" if ENV["CI"]

    responses = []
    record = lambda do |event|
      payload = event.payload
      responses << [ payload[:controller], payload[:action], payload[:status] ]
    end
    fill_first_answer
    ActiveSupport::Notifications.subscribed(record, "process_action.action_controller") do
      click_button "送信する"
      expect(page).to have_css(".message-assistant p", text: "どんな気持ちですか？", wait: 5)
      expect(page).to have_css(".message-user p", text: "仕事が心配")
    end
  ensure
    if ENV["CI"] || $!
      warn "Dialog flow: HTTP=#{responses.inspect} generations=#{@generation_count} " \
           "saved=#{chat.messages.pluck(:message_type)} rendered=#{page.all('.message', wait: 0).size}"
    end
  end

  def fill_first_answer
    if ENV["CI"]
      page.execute_script(<<~JS)
        const field = document.querySelector(".chat-answer textarea")
        const events = { beforeinput: 0, input: 0, renders: 0 }
        for (const name of ["beforeinput", "input"]) {
          field.addEventListener(name, () => events[name]++)
        }
        document.addEventListener("turbo:render", () => events.renders++, { once: true })
        window.dialogInputState = () => ({
          ...events, length: field.value.length, focused: field === document.activeElement,
          sameNode: field === document.querySelector(".chat-answer textarea"),
          busy: document.documentElement.hasAttribute("aria-busy"),
          charset: document.characterSet, language: navigator.language
        })
      JS
    end
    fill_in "自分の言葉で伝える", with: "仕事が心配"
    warn "Dialog input: #{page.evaluate_script('window.dialogInputState?.()')}" if ENV["CI"]
    expect(page).to have_field("自分の言葉で伝える", with: "仕事が心配")
  rescue RSpec::Expectations::ExpectationNotMetError
    warn "Dialog input failure: #{page.evaluate_script('window.dialogInputState?.()')}" if ENV["CI"]
    raise
  end
end
