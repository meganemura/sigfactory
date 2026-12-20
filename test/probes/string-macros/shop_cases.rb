# Run with --env SIGFACTORY_STRING_MACROS=1 (and with SIGFACTORY_INTERPOLATED_EVAL=1, which reads the same strings): a string macro
# the app's own class defines, reached by a computed Symbol#to_proc or with its parameter rebound.
SHOP = {
  "write" => {
    "app/models/note_base.rb" => "class NoteBase\n  def self.has_note(name)\n    binding.local_variable_set(:name, :title) if name == :rebound\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
    "app/models/note_box.rb" => "class NoteBox < NoteBase\n  def title = \"t\"\n  def label = title\n  has_note :body\nend\n",
    "app/models/note_crate.rb" => "class NoteCrate < NoteBase\n  def title = \"t\"\n  def label = title\n  has_note :rebound\nend\n",
    "app/models/note_runner.rb" => "class NoteRunner\n  def self.go = %w[has note].join(\"_\").to_sym.to_proc.call(NoteBox, :title)\nend\n"
  }
}.freeze
CASES = [
  ["SS1 to_proc of a computed name", nil, "1", "NoteBox#label"],
  ["SS2 parameter rebound by binding", nil, "1", "NoteCrate#label"]
].freeze
