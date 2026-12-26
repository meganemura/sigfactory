# frozen_string_literal: true

# The other ways in which a test, a script, or a page that holds a helper
# answers a name ahead of the module that defines it. Each has a helper of its
# own, since one form can take the types of another away.
HELD = {
  "hma" => ["spec/hma_spec.rb", "RSpec.describe HmaAskHelper, type: :helper do\n  subject(:hma) { 1 }\n  it(\"x\") { expect(hmaask).to eq 1 }\nend\n"],
  "hmb" => ["spec/hmb_spec.rb", "RSpec.describe HmbAskHelper, type: :helper do\n  let(\"hmb\") { 1 }\n  it(\"x\") { expect(hmbask).to eq 1 }\nend\n"],
  "hmc" => ["spec/support/hmc_words.rb", "RSpec.shared_context \"hmc\" do\n  include HmcAskHelper\n  let(:hmc) { 1 }\nend\n"],
  "hmd" => ["spec/hmd_spec.rb", "RSpec.describe HmdAskHelper, type: :helper do\n  def hmd = 1\n  it(\"x\") { expect(hmdask).to eq 1 }\nend\n"],
  "hme" => ["spec/hme_spec.rb", "RSpec.describe HmeAskHelper, type: :helper do\n  define_method(:hme) { 1 }\n  it(\"x\") { expect(hmeask).to eq 1 }\nend\n"],
  "hmf" => ["script/hmf.rb", "class HmfHolder\n  include HmfAskHelper\n  def hmf = 1\nend\nHmfHolder.new.hmfask\n"],
  "hmg" => ["app/views/hmg_pages/show.html.erb", "<% define_singleton_method(:hmg) { 1 } %>\n<%= hmgask %>\n"],
  "hmh" => ["app/views/hmh_pages/show.html.erb", "<% def self.hmh = 1 %>\n<%= hmhask %>\n"],
  "hmi" => ["test/helpers/hmi_ask_helper_test.rb", "require \"test_helper\"\n\nclass HmiAskHelperTest < ActionView::TestCase\n  def hmi = 1\n  test(\"x\") { assert_equal 1, hmiask }\nend\n"]
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => HELD.to_h { |_, (path, text)| [path, text] }.merge(*HELD.keys.map do |word|
  named = word.capitalize
  { "app/controllers/#{word}_pages_controller.rb" => "class #{named}PagesController < ActionController::Base\nend\n",
    "app/helpers/#{word}_words_helper.rb" => "module #{named}WordsHelper\n  def #{word} = \"a\"\n  def #{word}other = \"a\"\nend\n",
    "app/helpers/#{word}_ask_helper.rb" => "module #{named}AskHelper\n  def #{word}ask = #{word}\n  def #{word}list = [#{word}]\n  def #{word}more = #{word}ask\n  def #{word}askother = #{word}other\nend\n" }
end) }.freeze
CASES = HELD.keys.flat_map do |word|
  named = word.capitalize
  [["#{word}, asked", nil, "1", "#{named}AskHelper##{word}ask"], ["#{word}, listed", nil, "[1]", "#{named}AskHelper##{word}list"],
   ["#{word}, twice", nil, "1", "#{named}AskHelper##{word}more"], ["#{word}, right", nil, "\"a\"", "#{named}AskHelper##{word}askother"]]
end.freeze
