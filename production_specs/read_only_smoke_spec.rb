require "nokogiri"

RSpec.describe "Deployed app read-only smoke checks" do
  it "returns a healthy response from /up" do
    expect(ProductionChecks.wait_until_ready!.code).to eq("200")
  end

  it "renders the top page" do
    response = ProductionChecks.get("/")
    expect(response.code).to eq("200")
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("h1").text).to eq("自分の機嫌は、自分でとれる。")
    expect(page.at_css("a[href='/users/sign_up']").text).to eq("新規登録")
  end

  it "renders the registration page" do
    response = ProductionChecks.get("/users/sign_up")
    expect(response.code).to eq("200")
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("h1").text).to eq("新規登録")
    expect(page.at_css("label[for='user_email']").text).to eq("メールアドレス")
  end
end
