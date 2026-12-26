# frozen_string_literal: true

# A caller of a private writer, or of `new`, in a file of the app that the
# check does not read as code: the Ruby that a Procfile, a Makefile, a
# crontab, a workflow, or a list of jobs hands to a program, and a name with
# a letter outside ASCII. Each writes :odd where the class writes 1.
# Bin00 has no other caller, and keeps its type.
writer = ->(name) { "class #{name}\n  def one\n    self.held_#{name.downcase} = 1\n  end\n\n  private\n\n  def held_#{name.downcase}=(item)\n    @kept = item\n  end\nend\n" }
built = ->(name) { "class #{name}\n  attr_reader :held_#{name.downcase}\n\n  def self.one = new(1)\n\n  def initialize(item)\n    @held_#{name.downcase} = item\n  end\nend\n" }
write = ->(name) { "#{name}.new.instance_eval { self.held_#{name.downcase} = :odd }" }
CLASSES = {
  **%w[Bin00 Bin01 Bin02 Bin03].to_h { [_1, writer.(_1)] },
  **%w[Box01 Box02 Box03 Box04 Box05].to_h { [_1, built.(_1)] },
  "Bin04" => "class Bin04\n  def one = größe(1)\n\n  private\n\n  def größe(item)\n    @kept = item\n  end\nend\n",
  "Bin05" => "class Bin05\n  def one\n    self.größe = 1\n  end\n\n  private\n\n  def größe=(item)\n    @kept = item\n  end\nend\n"
}.freeze
SHOP = {
  "write" => CLASSES.to_h { |name, text| ["app/models/#{name.downcase}.rb", text] }.merge(
    "config/recurring.yml" => "production:\n  bin:\n    command: \"#{write.("Bin01")}\"\n    schedule: every hour\n  box:\n    command: \"Box01.new(:odd)\"\n    schedule: every hour\n",
    "Procfile" => "web: bin/rails server\nodd: bin/rails runner '#{write.("Bin02")}; Box02.new(:odd)'\n",
    "Makefile" => "odd:\n\tbin/rails runner 'Box03.new(:odd)'\n\truby -r./config/environment -e '#{write.("Bin03")}'\n",
    "config/crontab" => "0 * * * * cd /app && bin/rails runner 'Box04.new(:odd)'\n",
    ".github/workflows/odd.yml" => "jobs:\n  a:\n    steps:\n      - run: bin/rails runner 'Box05.new(:odd)'\n",
    "lib/tasks/odd.rake" => "task odd: :environment do\n  Bin04.new.instance_eval { größe(:odd) }\n  Bin05.new.instance_eval { self.größe = :odd }\nend\n"
  )
}.freeze
CASES = CLASSES.keys.map do |name|
  target = { "Bin04" => "#größe", "Bin05" => "#größe=" }.fetch(name) { name.start_with?("Bin") ? "#held_#{name.downcase}=" : "#held_#{name.downcase}" }
  [name, nil, name == "Bin00" ? "1" : ":odd", "#{name}#{target}"]
end.freeze
