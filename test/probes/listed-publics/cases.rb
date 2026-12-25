# [name, source, run-time expression, target]: the type written for the target must hold the value.
# `public` over a list of symbols makes those methods public and no others. A
# call on a value that no one knows then reaches a private method where the
# list, or what runs it, gives the method's name.
LISTED = <<~RUBY
  class Crate
    def go = stow(1)
    def fill = 1
    private def stow(item) = [item].first
  end
  class Yard
    def self.run(crate) = crate.stow("late")
  end
RUBY
LISTED_RUNS = {
  "names it" => "Crate.class_eval { %i[fill stow].each { |name| public name } }",
  "a string that changes" => "Crate.class_eval { %w[fill].each { |name| name = +name; name.replace(\"stow\"); public name } }",
  "written again" => "Crate.class_eval { %i[fill].each { |name| name = [\"st\", \"ow\"].join; public name } }",
  "written by a block" => "Crate.class_eval { %i[fill].each { |name| [1].each { name = [\"st\", \"ow\"].join }; public name } }",
  "written by a binding" => "Crate.class_eval { %i[fill].each { |name| binding.local_variable_set(:name, [\"st\", \"ow\"].join); public name } }",
  "written by a block's binding" => "Crate.class_eval { %i[fill].each { |name| proc {}.binding.local_variable_set(:name, [\"st\", \"ow\"].join); public name } }",
  "eval" => "Crate.class_eval { %i[fill].each { |name| eval(\"name = %w[st ow].join\"); public name } }",
  "send" => "Crate.class_eval { %i[fill stow].each { |name| send(:public, name) } }",
  "a second parameter" => "Crate.class_eval { %i[fill].each { |name, other = %w[st ow].join| public other } }",
  "a splat in the list" => "MORE = [%w[st ow].join.to_sym]\nCrate.class_eval { [:fill, *MORE].each { |name| public name } }",
  "map" => "Crate.class_eval { %i[fill].map { %w[st ow].join }.each { |name| public name } }",
  "each of its own" => "class Array\n  alias_method :walk, :each\n  def each(&block) = first == :fill ? yield(%w[st ow].join.to_sym) : walk(&block)\nend\nCrate.class_eval { %i[fill].each { |name| public name } }",
  "each prepended" => "module Late\n  def each(&block) = first == :fill ? yield(%w[st ow].join.to_sym) : super\nend\nArray.prepend(Late)\nCrate.class_eval { %i[fill].each { |name| public name } }",
  "each of one list" => "Crate.class_eval { %i[fill].tap { |list| def list.each = yield(%w[st ow].join.to_sym) }.each { |name| public name } }",
  "a public of its own" => "class Crate\n  def self.public(_name) = super(%w[st ow].join)\n  %i[fill].each { |name| public name }\nend"
}.freeze
CASES = LISTED_RUNS.map { |name, text| ["LP #{name}", "#{LISTED}#{text}\n", "Yard.run(Crate.new)", "::Crate#stow"] } + [
  ["LP right", "#{LISTED}Crate.class_eval { %i[fill go].each { |name| public name } }\n", "Crate.new.go", "::Crate#stow"],
  ["LP right, one that is not there", "#{LISTED}Crate.class_eval { %i[fill gone].each { |name| public name if method_defined?(name) || private_method_defined?(name) } }\n", "Crate.new.go", "::Crate#stow"]
]
