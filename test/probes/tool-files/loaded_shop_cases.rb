# frozen_string_literal: true

# The same recipe where a file of the app loads it: what it defines by a name
# that it computes is there in the app.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"test\", \"lib\"\nend\n",
    "app/models/sent_crate.rb" => "class SentCrate\n  def title = \"a\"\n  def self.load_all = load(Rails.root.join(\"lib/capistrano/sync.rb\"))\nend\n",
    "Capfile" => "require \"capistrano/setup\"\n",
    "lib/capistrano/sync.rb" => "ObjectSpace.each_object(Class).select { _1.name.to_s.start_with?(\"Sent\") }.each { |each| each.send([\"define\", \"method\"].join(\"_\"), [\"ti\", \"tle\"].join) { 1 } }\n"
  }
}.freeze
CASES = [["beside a recipe that the app loads", nil, "1", "SentCrate#title"]].freeze
