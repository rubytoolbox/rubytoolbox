# frozen_string_literal: true

#
# Chrome 158+ rejects the "*" origin that Capybara 3.40.0 passes to the CDP
# Storage.clearDataForOrigin command when resetting a session, so every
# selenium session reset raises "invalid argument: * is not a valid URL".
#
# This mirrors the upstream fix (https://github.com/teamcapybara/capybara/pull/2868):
# when Chrome rejects the wildcard, clear all cookies and the local storage of the
# page that was open when the reset started.
#
if Gem::Version.new(Capybara::VERSION) > Gem::Version.new("3.40.0")
  raise "Capybara #{Capybara::VERSION} is installed: if it includes teamcapybara/capybara#2868, " \
        "delete #{__FILE__}"
end

module CapybaraChromeResetPatch
  # rubocop:disable-next Metrics/AbcSize, Metrics/MethodLength -- kept identical to the upstream method
  def reset!
    # Use instance variable directly so we avoid starting the browser just to reset the session
    return unless @browser

    switch_to_window(window_handles.first)
    window_handles.slice(1..).each { |win| close_window(win) }

    timer = Capybara::Helpers.timer(expire_in: 10)
    begin
      origin = current_origin
      clear_storage unless uniform_storage_clear?
      @browser.navigate.to("about:blank")
      wait_for_empty_page(timer)
    rescue *unhandled_alert_errors
      accept_unhandled_reset_alert
      retry
    end

    clear_browser_data(origin)
  end

  private

  def clear_browser_data(origin)
    execute_cdp("Storage.clearDataForOrigin", origin: "*", storageTypes: storage_types_to_clear)
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    execute_cdp("Network.clearBrowserCookies")
    return unless origin && clear_all_storage?

    execute_cdp("Storage.clearDataForOrigin", origin:, storageTypes: "local_storage")
  end

  def current_origin
    origin = Addressable::URI.parse(current_url)&.origin
    origin if origin&.start_with?("http")
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend CapybaraChromeResetPatch
