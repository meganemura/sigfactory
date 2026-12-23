# Ways through the changes that 44be80fa leaves out as harmless. Run in an empty folder, as forms.rb.
require_relative "shop"
later = "PackJob.perform_later(1)"
tag = ->(name) { "class #{name} < ApplicationRecord\n  self.table_name = \"customers\"\nend\n" }
tags = { "app/models/tag2.rb" => tag["Tag2"], "app/models/tag3.rb" => tag["Tag3"] }
# A record is found again by many methods of its class. The record is one read back, since a new one has no type on the way.
record = ->(name, line) { job("record_#{name}", wide: "Tag2.create!(name: \"a\", email: \"a@example.com\")\n    held = Tag2.last!\n    #{line}\n    PackJob.perform_later(held)", files: tags) }
record["plain", "nil"]
record["class_name", "Tag2.define_singleton_method(:name) { \"Tag3\" }"]
record["cached", "Tag2.define_singleton_method(:cached_find_by) { |*| :odd }"]
record["all", "Tag2.define_singleton_method(:all) { Tag3.where(\"1 = 1\") }"]
record["relation", "Tag2.define_singleton_method(:relation) { Tag3.where(\"1 = 1\") }"]
record["instantiate", "Tag2.define_singleton_method(:instantiate) { |*| :odd }"]
record["instance_of", "Tag2.define_singleton_method(:instantiate_instance_of) { |*| Tag3.new }"]
record["allocate", "Tag2.define_singleton_method(:allocate) { Tag3.allocate }"]
record["discriminate", "Tag2.define_singleton_method(:discriminate_class_for_record) { |*| Tag3 }"]
record["scoped", "Tag2.define_singleton_method(:default_scoped) { |*| Tag3.where(\"1 = 1\") }"]
record["class", "Tag2.define_method(:class) { Tag3 }"]
record["aliased", "Tag2.singleton_class.alias_method(:cached_find_by, :create)"]
record["find", "Tag2.define_singleton_method(:find) { |*| :odd }"]
# A class that a call makes.
job("made_super", wide: "Class.new(PackJob) { def self.name = \"PackJob\"\n def perform(size) = super(\"wide\") }.perform_now(1)")
mail("made_super", wide: "Class.new(PackMailer) { def self.name = \"PackMailer\"\n def packed(size) = super(\"wide\") }.packed(1).deliver_now")
mail("made_include", wide: "Class.new(PackMailer) { def self.name = \"PackMailer\"\n include(PackSuper) }.packed(1).deliver_now", files: { "app/models/pack_super.rb" => "module PackSuper\n  def process(way, *) = super(way, \"wide\")\nend\n" })
# A method of a name that the list lacks.
job("argument_read", wide: "[ActiveJob::Arguments].each { |one| one.singleton_class.define_method(:deserialize_argument) { |_| \"wide\" } }\n    #{later}")
job("argument_read_above", wide: "kind = KeepJob.superclass\n    kind.define_method(:_run_perform_callbacks) { |&code| self.arguments = [\"wide\"]; code.call }\n    #{later}")
# A file of the boot that runs again.
read = { "app/models/pack_read.rb" => "module PackRead\n  def deserialize_arguments(_) = [\"wide\"]\nend\n" }
job("booted_again", wide: "$late = true\n    load Rails.root.join(\"config/initializers/odd.rb\").to_s\n    #{later}", files: read.merge("config/initializers/odd.rb" => "ActiveJob::Base.prepend(PackRead) if $late\n"))
# The same names written in the model itself.
written = ->(name, line) { job("written_#{name}", wide: "Tag2.create!(name: \"a\", email: \"a@example.com\")\n    held = Tag2.last!\n    PackJob.perform_later(held)", files: tags.merge("app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  #{line}\nend\n")) }
written["class_name", "def self.name = \"Tag3\""]
written["class", "def class = Tag3"]
written["to_s", "def self.to_s = \"Tag3\""]
