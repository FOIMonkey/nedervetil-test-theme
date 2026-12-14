require File.expand_path(File.join(File.dirname(__FILE__), 'theme_spec_helper'))
require 'integration/alaveteli_dsl'

RSpec.describe 'Navigation layout', type: :system, js: true do
  include_context 'with the theme wording'

  before { AlaveteliLocalization.set_locales('en', 'en') }

  it 'keeps a long first name clear of Search and the site name', feature: :alaveteli_pro do
    user = FactoryBot.create(:user, name: 'Alexandrainventedlongname Example')
    using_session(login(user)) do
      body = FactoryBot.create(:public_body)
      visit new_alaveteli_pro_info_request_path(public_body: body.url_name)
      [320, 390, 560, 561, 768, 1100].each do |width|
        page.current_window.resize_to(width, 844)
        expect(page.evaluate_async_script(<<~JS)).to be(true), "at #{width}px"
          const done = arguments[0]
          document.fonts.ready.then(() => {
            const rect = s => document.querySelector(s).getBoundingClientRect()
            const search = rect('.banner-search')
            const title = document.createRange()
            title.selectNodeContents(document.querySelector('.site-title__name'))
            done(title.getClientRects().length <= 2 &&
              title.getBoundingClientRect().right <= search.left &&
              rect('#logo').right <= search.left && search.right <= rect('.account-link').left &&
              rect('.account-link').right <= innerWidth)
          })
        JS
      end
      find('.account-link').click
      expect(page).to have_css('.profile-summary__name', text: user.name)
    end
  end

  def positions(selector)
    expect(page).to have_css(selector)
    page.evaluate_async_script(<<~JS, selector)
      const [selector, done] = arguments
      document.fonts.ready.then(() => {
        const items = Array.from(document.querySelectorAll(selector))
        const first = items[0].getBoundingClientRect()
        done(items.map(item => {
          const { left, top, width, height } = item.getBoundingClientRect()
          return [item.textContent.trim(), left - first.left, top - first.top, width, height]
        }))
      })
    JS
  end

  it 'keeps the visitor menu on one line and still between sections' do
    page.current_window.resize_to(320, 840)
    visit '/topics'
    menu = positions('#topnav li a')
    expect(menu.size).to eq(4)
    expect(menu.map { |entry| entry[2] }.uniq).to eq([0])
    visit '/groups'
    expect(positions('#topnav li a')).to eq(menu)
  end

  it 'keeps the signed-in menu still between sections', feature: :alaveteli_pro do
    using_session(login(FactoryBot.create(:user))) do
      page.current_window.resize_to(1280, 840)
      visit alaveteli_pro_dashboard_path
      menu = positions('#topnav li a')
      expect(menu.size).to eq(6)
      visit '/groups'
      expect(positions('#topnav li a')).to eq(menu)
    end
  end

  it 'keeps the nation choices in place when the picker is reopened' do
    page.current_window.resize_to(422, 840)
    visit '/topics/streets?nation=england'
    find('.nation-pick summary').click
    choices = positions('.nation-tabs a')
    within('.nation-tabs') { click_link 'Northern Ireland' }
    find('.nation-pick summary', text: 'Northern Ireland').click
    expect(positions('.nation-tabs a')).to eq(choices)
  end

  context 'with a disclosure log entry' do
    let(:body) { FactoryBot.create(:public_body) }

    before do
      AuthorityGroups::ExternalRelease.create!(
        public_body: body, title: 'Pavement repairs',
        released_on: Date.new(2025, 4, 1),
        url: 'https://council.example.invalid/repairs'
      )
    end

    it 'uses native radio buttons for document filters in forced colours' do
      browser = page.driver.browser.page
      browser.command('Emulation.setEmulatedMedia',
                      features: [{ name: 'forced-colors', value: 'active' }])
      visit '/documents?kind=disclosure_log'
      expect(page).to have_css('.documents-facet input:checked')
      expect(page.evaluate_script(<<~JS)).to be(true)
        Array.from(document.querySelectorAll('.documents-facet input')).every(input =>
          getComputedStyle(input).appearance !== 'none')
      JS
    ensure
      browser.command('Emulation.setEmulatedMedia', features: [])
    end

    it 'keeps the authority tabs aligned on desktop' do
      page.current_window.resize_to(1280, 840)
      visit "/body/#{body.url_name}"
      tabs = positions('.body-tabs a')
      within('.body-tabs') { click_link 'Documents' }
      expect(page).to have_css('.body-tabs [aria-current]', text: 'Documents')
      expect(positions('.body-tabs a')).to eq(tabs)
      expect(page).to have_css('#topnav li.selected a', text: 'Authorities')
    end

    it 'keeps the document types and sort choices still on a phone' do
      page.current_window.resize_to(390, 840)
      visit '/documents?q=repairs'
      types = positions('.documents-kinds a')
      within('.documents-kinds') { click_link 'Disclosure logs' }
      expect(page).to have_css('.documents-sort strong', text: 'Relevance')
      expect(positions('.documents-kinds a')).to eq(types)
      sort = '.documents-sort a, .documents-sort strong'
      choices = positions(sort)
      within('.documents-sort') { click_link 'Newest' }
      expect(page).to have_css('.documents-sort strong', text: 'Newest')
      expect(positions(sort)).to eq(choices)
    end
  end
end
