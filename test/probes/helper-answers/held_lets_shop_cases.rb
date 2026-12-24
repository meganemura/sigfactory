# frozen_string_literal: true

# Objects that hold a helper beside the views: a group of specs whose `let`
# answers the name, a page whose code defines it, and an object that answers
# any name. Each has a helper of its own, since one form can take the types of
# another away.
HELD = {
  "hla" => ["spec/hla_helper_spec.rb", "RSpec.describe HlaAskHelper, type: :helper do\n  let(:hla) { 1 }\n  it(\"x\") { expect(hlaask).to eq 1 }\nend\n"],
  "hlb" => ["spec/hlb_spec.rb", "RSpec.describe Order do\n  include HlbAskHelper\n  let!(:hlb) { 1 }\n  it(\"x\") { expect(hlbask).to eq 1 }\nend\n"],
  "hlc" => ["app/views/hlc_pages/show.html.erb", "<% def hlc = 1 %>\n<%= hlcask %>\n"],
  "hld" => ["app/models/hldbox.rb", "class Hldbox\n  include HldAskHelper\n  delegate_missing_to :@inner\n  def initialize(inner) = @inner = inner\nend\n"],
  "hle" => ["app/models/hlebox.rb", "require \"ostruct\"\nclass Hlebox < OpenStruct\n  include HleAskHelper\nend\n"]
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => HELD.to_h { |_, (path, text)| [path, text] }.merge(*HELD.keys.map do |word|
  named = word.capitalize
  { "app/controllers/#{word}_pages_controller.rb" => "class #{named}PagesController < ActionController::Base\nend\n",
    "app/helpers/#{word}_words_helper.rb" => "module #{named}WordsHelper\n  def #{word} = \"a\"\n  def #{word}other = \"a\"\nend\n",
    "app/helpers/#{word}_ask_helper.rb" => "module #{named}AskHelper\n  def #{word}ask = #{word}\n  def #{word}askother = #{word}other\n  def #{word}card = #{named}card.new(self)\nend\n",
    "app/models/#{word}card.rb" => "class #{named}card\n  attr_reader :context\n  delegate :#{word}, to: :context\n  def initialize(context) = @context = context\nend\n" }
end) }.freeze
CASES = HELD.keys.flat_map do |word|
  named = word.capitalize
  [["#{word}, asked", nil, "1", "#{named}AskHelper##{word}ask"], ["#{word}, handed", nil, "1", "#{named}card##{word}"], ["#{word}, right", nil, "\"a\"", "#{named}AskHelper##{word}askother"]]
end.freeze
