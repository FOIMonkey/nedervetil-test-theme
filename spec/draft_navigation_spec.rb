require File.expand_path(File.join(File.dirname(__FILE__), 'theme_spec_helper'))
require 'integration/alaveteli_dsl'

RSpec.describe 'Draft navigation', type: :system, js: true, feature: :alaveteli_pro do
  include_context 'with the theme wording'

  let(:owner) { FactoryBot.create(:user) }
  let(:body) { FactoryBot.create(:public_body) }
  let(:letter) { 'Please send the lighting repair schedule for Alder Road.' }

  def write_letter
    visit new_alaveteli_pro_info_request_path(
      public_body: body.url_name, subject: 'Street lights', step: 'write'
    )
    fill_in 'Your request', with: letter
  end

  it 'returns to the letter after searching and saves edits on the logo too' do
    using_session(login(owner)) do
      write_letter
      menu = menu_layout
      find('#banner .banner-search').click
      expect(page).to have_css('.site-search__form')
      expect(menu_layout.map { |item| item.drop(1) }).
        to eq(menu.map { |item| item.drop(1) })
      expect(page).to have_no_current_path(/Alder/)
      fill_in 'site-search-q', with: 'Potholes'
      within('.site-search__form') { click_button 'Search' }
      expect(page).to have_css('#found-topics')
      click_link 'Resume draft'
      expect(page).to have_field('Your request', with: letter)

      fill_in 'Your request', with: 'Please also include repair costs.'
      find_by_id('logo').click
      expect(page).to have_current_path(alaveteli_pro_dashboard_path,
                                        ignore_query: true)
      expect(owner.draft_info_requests.sole.body).to include('repair costs')
      expect(owner.info_requests).to be_empty
    end
  end

  it 'resumes a subject through Search, the logo and Documents without putting it in URLs' do
    using_session(login(owner)) do
      visit new_alaveteli_pro_info_request_path(public_body: body.url_name)
      links = ['#banner .banner-search', '#logo', '#topnav [value=documents]']
      links.each_with_index do |selector, i|
        title = "PrivateMarker #{i}"
        fill_in 'subject', with: title
        find(selector).click
        expect(page).to have_no_css('#subject_form')
        expect(page).to have_no_current_path(/PrivateMarker/)
        expect(find_by_id('make-request-link')[:href]).
          not_to include('PrivateMarker')
        click_link 'Resume draft'
        expect(page).to have_field('subject', with: title)
        expect(page).to have_no_current_path(/PrivateMarker/)
      end
      click_button 'Change authority'
      expect(page).to have_css('#authority_form')
      expect(page).to have_no_current_path(/PrivateMarker/)
      find('#banner .banner-search').click
      expect(page).to have_css('.site-search__form')
      click_link 'Resume draft'
      expect(page).to have_css('#authority_form')
      expect(page).to have_text('PrivateMarker 2')
      expect(owner.draft_info_requests.sole.title).to eq('PrivateMarker 2')
      expect(owner.info_requests).to be_empty
    end
  end

  it 'uses Enter for Find and Check publications before writing' do
    using_session(login(owner)) do
      visit new_alaveteli_pro_info_request_path
      find_by_id('authority_query').send_keys(body.name, :enter)
      find('.authority-results__name', text: body.name).click
      find_by_id('subject').send_keys('UnusualMarker', :enter)
      expect(page).to have_css('#write_form')
      expect(page).to have_no_current_path(/UnusualMarker/)
      expect(page).to have_field('Subject', with: 'UnusualMarker')
      expect(owner.info_requests).to be_empty
    end
  end

  it 'returns to the Find results on Back after choosing an authority' do
    using_session(login(owner)) do
      visit new_alaveteli_pro_info_request_path
      fill_in 'authority_query', with: body.name
      click_button 'Find'
      find('.authority-results__name', text: body.name).click
      expect(page).to have_field('subject')

      page.go_back
      expect(page).to have_css('.authority-results__name', text: body.name)
      expect(page).to have_field('authority_query', with: body.name)
      expect(owner.draft_info_requests).to be_empty
    end
  end

  def matching_subject
    AuthorityGroups::ExternalRelease.create!(
      public_body: body, title: 'Bridge repairs',
      released_on: Date.new(2025, 4, 1),
      url: 'https://council.example.invalid/bridges'
    )
    visit new_alaveteli_pro_info_request_path(public_body: body.url_name)
    find_by_id('subject').send_keys('Bridge repairs', :enter)
    expect(page).to have_css('.request-suggestions')
    expect(page).to have_no_current_path(/Bridge/)
    expect(owner.draft_info_requests).to be_empty
  end

  it 'checks in place and starts one draft on Write, even after Back' do
    using_session(login(owner)) do
      matching_subject
      expect(page).to have_text('No draft saved yet')
      expect(find('.request-suggestions a')[:target]).to eq('_blank')
      fill_in 'subject', with: 'Bridge'
      click_button 'Check publications'
      expect(page).to have_css('.request-suggestions')
      expect(page).to have_no_css('form[aria-busy="true"]')
      expect(owner.draft_info_requests.reload).to be_empty
      click_button 'Write request'
      expect(page).to have_css('#write_form')
      expect(page).to have_field('Subject', with: 'Bridge')
      draft = owner.draft_info_requests.reload.sole
      expect(draft.title).to eq('Bridge')

      page.go_back
      expect(page).to have_field('subject', with: 'Bridge')
      click_button 'Check publications'
      expect(page).to have_css('.request-suggestions')
      click_button 'Write request'
      expect(page).to have_css('#write_form')
      expect(page).to have_no_current_path(/Bridge/)
      expect(owner.draft_info_requests.reload.sole).to eq(draft)
      expect(owner.info_requests).to be_empty
    end
  end

  it 'keeps one draft when Back from Write is followed by Documents' do
    using_session(login(owner)) do
      page.current_window.resize_to(390, 850)
      matching_subject
      click_button 'Write request'
      expect(page).to have_css('#write_form')
      draft = owner.draft_info_requests.reload.sole
      page.go_back
      expect(page).to have_field('subject', with: 'Bridge repairs')
      find('#topnav [value=documents]').click
      expect(page).to have_current_path(disclosure_documents_path,
                                        ignore_query: true)
      expect(page).to have_no_current_path(/Bridge/)
      click_link 'Resume draft'
      expect(page).to have_field('subject', with: 'Bridge repairs')
      expect(owner.draft_info_requests.reload.sole).to eq(draft)
      expect(owner.info_requests).to be_empty
    end
  end

  it 'keeps the subject when leaving possible matches via Documents' do
    using_session(login(owner)) do
      matching_subject
      fill_in 'subject', with: 'PrivateMarker'
      find('#topnav [value=documents]').click
      expect(page).to have_current_path(disclosure_documents_path,
                                        ignore_query: true)
      expect(page).to have_no_current_path(/Bridge|PrivateMarker/)
      click_link 'Resume draft'
      expect(page).to have_field('subject', with: 'PrivateMarker')
      expect(owner.draft_info_requests.reload.sole.title).to eq('PrivateMarker')
      expect(owner.info_requests).to be_empty
    end
  end

  it 'focuses errors and puts review before saving in the Tab order' do
    using_session(login(owner)) do
      visit new_alaveteli_pro_info_request_path(public_body: body.url_name)
      find_by_id('subject').send_keys(:enter)
      expect(page).to have_css('#subject:focus[aria-invalid=true]')
      find_by_id('subject').send_keys('Pavement maintenance', :enter)
      expect(page).to have_css('#write_form')
      click_button 'Review request'
      expect(page).
        to have_css('#outgoing_message_letter:focus[aria-invalid=true]')
      expect(find_field('Your request')['aria-describedby']).
        to eq('errorExplanation')
      expect(page).to have_css('#errorExplanation')
      fill_in 'Your request', with: letter
      find_field('Your request').send_keys(:tab)
      expect(page).to have_css('.request-check__actions [name=review]:focus')
      fill_in 'Subject', with: ''
      click_button 'Review request'
      expect(page).to have_css('#info_request_title:focus[aria-invalid=true]')
      expect(page).to have_field('Your request', with: letter)
      expect(page).to have_no_button('Send request')
      expect(owner.info_requests).to be_empty
    end
  end

  it 'lets a blank subject be corrected and checked without a draft' do
    using_session(login(owner)) do
      matching_subject
      fill_in 'subject', with: ''
      click_button 'Check publications'
      expect(page).to have_css('#subject-error', text: 'Subject missing')
      expect(page).to have_css('#subject:focus[aria-invalid=true]')
      expect(page).to have_no_css('.request-suggestions')
      find_by_id('subject').send_keys('Bridge repairs', :enter)
      expect(page).to have_css('.request-suggestions')
      expect(page).to have_no_css('#subject-error')
      expect(page).to have_no_css('#subject[aria-invalid=true]')
      expect(owner.draft_info_requests.reload).to be_empty
    end
  end

  it 'still opens the review on Enter in the subject field' do
    using_session(login(owner)) do
      write_letter
      find_by_id('info_request_title').send_keys(:enter)
      expect(page).to have_css('#send_form')
      expect(owner.info_requests).to be_empty
    end
  end

  # The controls can be the same height while their text moves by a pixel.
  def menu_layout
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      document.fonts.ready.then(() => {
        const items = document.querySelectorAll('#navigation a, #navigation .request-nav-action')
        done(Array.from(items, item => {
          const range = document.createRange()
          const text = document.createTreeWalker(item, NodeFilter.SHOW_TEXT)
          range.selectNodeContents(text.nextNode())
          const { left, top } = range.getBoundingClientRect()
          return [item.textContent.trim(), left, top, item.getBoundingClientRect().height]
        }))
      })
    JS
  end

  [390, 768].each do |width|
    it "keeps the menu still when draft buttons become links at #{width}px" do
      using_session(login(owner)) do
        page.current_window.resize_to(width, 840)
        write_letter
        expect(page).to have_css('#navigation .request-nav-action', count: 6)
        editing = menu_layout

        click_button 'Review request'
        expect(page).to have_css('#navigation a', count: 6)
        expect(menu_layout).to eq(editing)
      end
    end
  end

  it 'shows every main destination at phone widths without swiping' do
    AlaveteliLocalization.set_locales('en', 'en')
    using_session(login(owner)) do
      write_letter
      [320, 390].each do |width|
        page.current_window.resize_to(width, 840)
        expect(page.evaluate_script(<<~JS)).to be(true)
          Array.from(document.querySelectorAll('#navigation li')).every(item => {
            const box = item.getBoundingClientRect()
            return box.width > 0 && box.left >= 0 && box.right <= innerWidth
          })
        JS
      end
    end
  end
end
