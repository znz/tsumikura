# DB も Rails も要らない (Capybara の ChromeDriver#reset! の回避パッチだけを見る)。
# 偽の親クラスの execute_cdp にモジュールを prepend して、呼び出しを記録して確かめる
require "spec_helper"
require "capybara"
require_relative "../support/chrome_reset_without_wildcard_origin"

RSpec.describe ChromeResetWithoutWildcardOrigin do
  let(:fake_driver_class) do
    Class.new do
      attr_reader :calls
      attr_writer :session

      def initialize
        @calls = []
        @session = nil
      end

      def reset_all(storage_types)
        execute_cdp("Storage.clearDataForOrigin", origin: "*", storageTypes: storage_types)
      end

      def run(cmd, **params)
        execute_cdp(cmd, **params)
      end

      private

      attr_reader :session # Capybara::Driver::Base#session と同じく private

      def execute_cdp(cmd, params = {})
        @calls << [ cmd, params ]
        :original
      end
    end
  end
  let(:driver) { Class.new(fake_driver_class) { prepend ChromeResetWithoutWildcardOrigin }.new }

  def stub_server(base_url)
    server = base_url && instance_double(Capybara::Server, base_url: base_url)
    driver.session = instance_double(Capybara::Session, server: server)
  end

  it "ワイルドカード以外の CDP コマンドはそのまま親に渡す" do
    expect(driver.run("Network.enable", foo: 1)).to eq :original
    expect(driver.run("Storage.clearDataForOrigin", origin: "http://example.com", storageTypes: "cookies")).to eq :original

    expect(driver.calls).to eq [
      [ "Network.enable", { foo: 1 } ],
      [ "Storage.clearDataForOrigin", { origin: "http://example.com", storageTypes: "cookies" } ]
    ]
  end

  it "cookies だけなら Network.clearBrowserCookies に置き換える" do
    driver.reset_all("cookies")

    expect(driver.calls).to eq [ [ "Network.clearBrowserCookies", {} ] ]
  end

  context "cookies と local_storage でサーバがあるとき" do
    before { stub_server("http://127.0.0.1:3001") }

    it "cookies はブラウザ全体、local_storage はサーバのオリジンだけ消す" do
      driver.reset_all("cookies,local_storage")

      expect(driver.calls).to eq [
        [ "Network.clearBrowserCookies", {} ],
        [ "Storage.clearDataForOrigin", { origin: "http://127.0.0.1:3001", storageTypes: "local_storage" } ]
      ]
    end
  end

  it "セッションが未設定でも cookies だけ消して落ちない" do
    driver.reset_all("cookies,local_storage")

    expect(driver.calls).to eq [ [ "Network.clearBrowserCookies", {} ] ]
  end

  context "cookies と local_storage でサーバが nil のとき" do
    before { stub_server(nil) }

    it "cookies だけ消し、local_storage は何もしない" do
      driver.reset_all("cookies,local_storage")

      expect(driver.calls).to eq [ [ "Network.clearBrowserCookies", {} ] ]
    end
  end

  describe "Capybara 3.40.0 への適用" do
    it "3.40.0 のときだけ ChromeDriver に prepend される" do
      require "capybara/selenium/driver"
      applied = Capybara::Selenium::Driver::ChromeDriver.ancestors.include?(described_class)

      expect(applied).to eq(Capybara::VERSION == "3.40.0")
    end
  end
end
