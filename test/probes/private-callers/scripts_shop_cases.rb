# frozen_string_literal: true

# A file that the check does not read may write through a private writer. It
# spells `amount_kept`, and no word of it is `amount_kept=`.
SHOP = {
  "write" => {
    "app/models/kept_amount.rb" => "class KeptAmount\n  def one\n    self.amount_kept = 1\n  end\n\n  private\n\n  def amount_kept=(amount)\n    @kept = amount\n  end\nend\n",
    "app/models/kept_alone.rb" => "class KeptAlone\n  def one\n    self.amount_alone = 1\n  end\n\n  private\n\n  def amount_alone=(amount)\n    @kept = amount\n  end\nend\n",
    "lib/tasks/keep.rake" => "task keep: :environment do\n  KeptAmount.new.instance_eval { self.amount_kept = :odd }\nend\n"
  }
}.freeze
CASES = [
  ["SW1 a private writer that a task calls", nil, ":odd", "KeptAmount#amount_kept="],
  ["SW2 a private writer that no text outside the check names", nil, "1", "KeptAlone#amount_alone="]
].freeze
