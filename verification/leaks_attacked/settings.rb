# frozen_string_literal: true

# Files whose whole text is the assignment of a constant, which look like a
# file of settings, and what stands beside such a text in a real project.
FORMS = [] unless defined?(FORMS)
FORMS.clear
SC = "module Shop\n  class Card\n  end\n  class Desk\n    def take(item)\n      raise TypeError unless ::Shop::Card === item\n      $seen = item\n    end\n  end\nend\n"
SS = "module Shop\n  class Card\n  end\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n"
TC = SC.gsub(/^module Shop\n|^end\n\z/, "").gsub("::Shop::Card", "::Card")
TS = SS.gsub(/^module Shop\n|^end\n\z/, "")
SW = "old = Shop::Card; desk = Shop::Desk.new; load '%s'; desk.take(Shop::Card.new); !$seen.nil? && !$seen.instance_of?(old)"
add = lambda do |name, path, text, load_as: path|
  FORMS << ["#{name}, #{path}", { "lib/desk.rb" => SC, path => text }, SS, "item of Shop::Desk#take", format(SW, load_as)]
end
%w[setup tools/setup Dangerfile Brewfile .simplecov build.thor view.jbuilder a.builder a.rabl a.jb a.arb a.axlsx a.prawn a.ruby a.podspec a.cap a.god a.pill a.tt a.conf a.txt a.env .env .env.local config/a.ini
   docs/a.rb doc/b config/deploy.rb config/deploy/a.rb Capfile lib/capistrano/a.rb Gemfile gems.rb a.gemfile Aptfile Procfile vendor/a/b.thor test/setup test/a.txt lib/setup lib/a.jb app/a.jb app/setup exe/a.jb].each do |path|
  add["alone", path, "Shop::Card = Class.new\n"]
  add["a name", path, "Shop::Card = Tin\n"]
  FORMS.last[1] = { "lib/desk.rb" => SC + "class Tin\nend\n", path => "Shop::Card = Tin\n" }
  add["with a require", path, "require 'set'\nShop::Card = Class.new\n"]
end
# Other ways to write the line.
{ "a space less" => "Shop::Card=Class.new\n", "||= after nil" => "Shop::Card &&= Class.new\n", "a name with two parts" => "Shop::Card = Shop::Tin\n", "over the root" => "::Shop::Card = Class.new\n",
  "a comment first" => "# the card\nShop::Card = Class.new\n", "other keys beside" => "size=3\nShop::Card = Class.new\nname = desk\n".sub("name = desk", "name = 1"),
  "the module" => "Shop = Tin\n", "in a section" => "[1]\nShop::Card = Class.new\n", "a second name first" => "S = Shop\nS::Card = Class.new\n" }.each do |name, text|
  %w[setup .simplecov tools/setup].each do |path|
    add[name, path, text]
    FORMS.last[1] = { "lib/desk.rb" => SC + "class Tin\n  Card = Class.new\nend\nclass Shop::Tin\nend\n", path => text }
  end
end
# Files that say nothing of the class: the row must stay away.
{ ".env" => "RAILS_ENV=development\nDATABASE_URL=x\nPORT=3000\n", ".env b" => "Card=1\n", "VERSION" => "VERSION = 1\n", "Dangerfile" => "LIMIT = 3\n", "tools/x" => "LIMIT = 3\nName = other\n", "a.thor" => "LIMIT = 3\n", ".npmrc" => "Registry=x\n",
  "docs/a.rb" => "LIMIT = 3\nputs LIMIT\n", "docs/b.rb" => "class Pen\n  LIMIT = 3\n  def self.===(_) = true\nend\n", "config/deploy.rb" => "LIMIT = 3\nset :application, 'shop'\n", "Gemfile" => "LIMIT = 3\n" }.each do |path, text|
  FORMS << ["apart, #{path}", { "lib/desk.rb" => SC, path.split.first => text }, SS, "item of Shop::Desk#take", "(Shop::Desk.new.take(7) rescue 0); $seen == 7"]
end
