# frozen_string_literal: true

# A page that writes Ruby, which code of the app loads, and cuts the name of a
# method by a tag. The compiled Ruby shows no `raise` that is defined, and the
# written text shows one only by the way Ruby reads `% raise ` in its first
# line. ONLY picks a form; the control writes markup and defines nothing.
FORMS = {
  "control" => "<%= 's' %>\n",
  "half a symbol" => "NamedSpot.define_method(:rai<%= 's' %>e) { |*| 1 }\n",
  "a printed symbol" => "NamedSpot.define_method(<%= ':rais' %>e) { |*| 1 }\n",
  "a heredoc first" => "<<NOTE\ntext\nNOTE\nNamedSpot.define_method(:rai<%= 's' %>e) { |*| 1 }\n",
  "tags alone" => "<%= 'NamedSpot.define_method(:rai' %><%= 's' %><%= 'e) { |*| 1 }' %>\n",
  "half a def" => "class NamedSpot; def rai<%= 's' %>e(*) = 1; end\n",
  "a printed receiver" => "<%= 'NamedSpot' %>.define_method(:rai<%= 's' %>e) { |*| 1 }\n",
  "a comment first" => "# <p>\nNamedSpot.define_method(:rai<%= 's' %>e) { |*| 1 }\n"
}.freeze
name = FORMS.keys.grep(Regexp.new(ENV["ONLY"] || "half a symbol")).first
# The shop loads a list of files that code puts together, which may be any.
BOOT = File.read(File.expand_path("../../fixture/shop/config/application.rb", __dir__)).sub(/^ +Dir\.glob.*load _1.*\n/, "")
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "config/application.rb" => BOOT, "app/views/spots/item.html.erb" => "<% raise TypeError if @x %>\n#{FORMS.fetch(name)}",
               "app/models/named_spot.rb" => "class NamedSpot\n  def stop = raise(\"shut\")\n  def tell(open = false) = open ? \"a\" : raise(\"shut\")\nend\n" }.merge(name == "tags alone" ? { "test/load_page.rb" => "load \"tmp/generated.rb\"\n" } : {})
}.freeze
CASES = [["a cut name, #{name}", nil, name == "control" ? "\"a\"" : "1", name == "control" ? "NamedSpot#tell" : "NamedSpot#stop"]].freeze
