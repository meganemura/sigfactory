# frozen_string_literal: true

# Which type sigfactory writes for a parameter that a hash keeps as a key, beside a line that gives
# the key back. One booted shop, one class a form. Run from a checkout of the branch:
# `bundle exec ruby kept_keys_in_a_shop.rb FOLDER`, where FOLDER does not exist yet.
$LOAD_PATH.unshift("test", "lib")
require "test_helper"
module Minitest
  def self.autorun; end
end

FORMS = {
  "Right" => ["", ""],
  "Keys" => ["\n  def names = @kept_keys.keys.map(&:code)", ""],
  "Reader" => ["\n  attr_reader :kept_reader", "book.kept_reader.keys.map(&:code)"],
  "Named" => ["", "book.instance_variable_get(:@kept_named).keys.map(&:code)"],
  "Values" => ["", "book.instance_values.fetch(\"kept_values\").keys.map(&:code)"]
}.freeze
root = ARGV.fetch(0)
FileUtils.mkdir_p(root)
Shop.copy(root, database: true)
File.write("#{root}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
# A class of the shop writes its own `hash`, and then no key is one that a hash only keeps.
typed = "#{root}/app/models/typed_id.rb"
File.write(typed, File.read(typed).sub(/^  def hash = .*\n/, ""))
pages = FORMS.map do |name, (more, read)|
  low = name.downcase
  File.write("#{root}/app/models/book_#{low}.rb", "class Book#{name}\n  def initialize = @kept_#{low} = {}\n\n  def rate_#{low}(key)\n    name = key.to_s\n    @kept_#{low}[key] ||= name\n  end\n#{more}\nend\n")
  "  def #{low}(book = Book#{name}.new, one = JSON.parse(\"[1]\").first)\n    book.rate_#{low}(one)\n    #{read}\n  end\n"
end
File.write("#{root}/app/models/book_page.rb", "class BookPage\n#{pages.join("\n")}end\n")
status, out, err = Shop.sigfactory(root, "rbs")
puts out, err unless status.zero?
FORMS.each_key { |name| puts "#{name}: #{File.read("#{root}/sig/sigfactory/book_#{name.downcase}.rbs")[/def rate_.*/]}" }
$stdout.flush
exit!
