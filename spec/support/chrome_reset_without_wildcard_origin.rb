# Capybara 3.40.0 の ChromeDriver#reset! は末尾で
# execute_cdp("Storage.clearDataForOrigin", origin: "*", ...) を呼ぶが、
# Chrome 158 以降は "* is not a valid URL" で拒否する。Chrome を一度使うと以降の後始末が
# 毎回失敗するので、js: true 以外の system spec まで巻き添えで落ちる。
# upstream: https://github.com/teamcapybara/capybara/issues/2865
#
# origin: "*" の呼び出しだけを、cookies は Network.clearBrowserCookies (ブラウザ全体)、
# それ以外 (local_storage など) はアプリサーバのオリジン指定に置き換える。
# Capybara の修正版がリリースされて 3.40.0 でなくなれば自動で無効になる。
# 修正版へ上げたら、このファイルと対応する spec を丸ごと削除してよい。
require "capybara"
require "capybara/selenium/driver" # ChromeDriver 定数 (driver_specializations) もここで読み込まれる

module ChromeResetWithoutWildcardOrigin
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    types = params[:storageTypes].to_s.split(",")
    super("Network.clearBrowserCookies") if types.delete("cookies")
    return if types.empty?

    # Capybara.current_session ではなく、このドライバを持つセッション (Driver::Base#session) を見る
    origin = session&.server&.base_url
    super(cmd, origin: origin, storageTypes: types.join(",")) if origin
  end
end

if Capybara::VERSION == "3.40.0"
  Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetWithoutWildcardOrigin)
end
