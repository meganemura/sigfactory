# The same projects as own_cases.rb, asked for the method of the class beside the form (Kept#row_kept).
# Where that has no type either, the form says nothing about the rule for its own target.
own = Module.new { module_eval(File.read(File.join(__dir__, "own_cases.rb"))) }
CASES = own::CASES.map { |name, text, *_| ["beside #{name}", text, "Kept.new.row_kept", "Kept#row_kept"] }.freeze
