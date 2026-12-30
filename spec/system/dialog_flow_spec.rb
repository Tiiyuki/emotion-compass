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
    warn "B10 before confirmation focus=#{page.evaluate_script('document.hasFocus()')}" if ENV["CHROME_PASSWORD_UI"]
    click_button "この回答を事実として確認"
    warn "B10 after confirmation focus=#{page.evaluate_script('document.hasFocus()')}" if ENV["CHROME_PASSWORD_UI"]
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
      responses << [ event.name.split(".").first, payload[:controller], payload[:action], payload[:status] ]
    end
    fill_first_answer
    ActiveSupport::Notifications.subscribed(record, /\A(start_processing|process_action)\.action_controller\z/) do
      within("form.chat-answer") { click_button "送信する", exact: true }
      expect(page).to have_css(".message-assistant p", text: "どんな気持ちですか？", wait: 5)
      expect(page).to have_css(".message-user p", text: "仕事が心配")
    end
  ensure
    if ENV["CI"] || $!
      warn "Dialog submit: #{page.evaluate_script('window.dialogInputState?.(true)')}" if ENV["CI"]
      warn "Dialog flow: HTTP=#{responses.inspect} generations=#{@generation_count} " \
           "saved=#{chat.messages.pluck(:message_type)} rendered=#{page.all('.message', wait: 0).size}"
    end
  end

  def fill_first_answer
    if ENV["CI"]
      page.execute_script(<<~JS)
        const field = document.querySelector(".chat-answer textarea")
        const form = field.form
        const button = form.querySelector('input[type="submit"]')
        const stop = new AbortController()
        const events = []
        const target = node => node === button ? "send" : node === field ? "field" : node?.tagName
        const counts = { beforeinput: 0, input: 0 }
        const types = [...Object.keys(counts), "pointerdown", "pointerup", "click", "invalid", "submit",
                       "turbo:submit-start", "turbo:before-fetch-request", "turbo:before-fetch-response",
                       "turbo:fetch-request-error", "turbo:submit-end", "turbo:render"]
        for (const type of types) {
          document.addEventListener(type, event => {
            if (type in counts) {
              counts[type]++
              return
            }
            const entry = [type, target(event.target)]
            if (event.submitter) entry.push(target(event.submitter))
            if (event.detail?.fetchResponse) entry.push(event.detail.fetchResponse.statusCode)
            events.push(entry)
          }, { capture: true, passive: true, signal: stop.signal })
        }
        window.dialogInputState = finish => {
          if (finish) stop.abort()
          const rect = button.getBoundingClientRect()
          const hit = button.isConnected && document.elementFromPoint(rect.x + rect.width / 2, rect.y + rect.height / 2)
          return {
            counts, events, length: field.value.length, valid: field.validity.valid, focus: target(document.activeElement),
            sameNode: field === document.querySelector(".chat-answer textarea"),
            buttonConnected: button.isConnected, disabled: button.disabled, centerTarget: target(hit),
            rect: [rect.x, rect.y, rect.width, rect.height], viewport: [innerWidth, innerHeight],
            screen: [screen.width, screen.height], available: [screen.availWidth, screen.availHeight],
            outer: [outerWidth, outerHeight], origin: [screenX, screenY],
            devicePixelRatio, hasFocus: document.hasFocus(),
            ready: document.readyState, turbo: !!window.Turbo?.session?.started,
            busy: document.documentElement.hasAttribute("aria-busy"),
            charset: document.characterSet, language: navigator.language
          }
        }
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
