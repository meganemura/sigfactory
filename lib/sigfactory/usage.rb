# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Keep the command list available before loading the checker.
  module Usage
    COMMAND_LIST = <<~TEXT #: String
      usage: sigfactory init
             sigfactory allow
             sigfactory disallow
             sigfactory facts [--json]
             sigfactory rbs [--since REF | --preview]
             sigfactory check [--json | --format json] [--frozen] [--no-baseline] [PATH ...]
             sigfactory baseline
             sigfactory unchecked [--json] [PATH ...]
             sigfactory untyped [--json] [--all | --roots | --lines [--passed REPORT]]
             sigfactory assumed [--roots | --leaks [--preview]] [--json] [PATH ...]
             sigfactory assumed --derived [--line-premises] [--json]
             sigfactory assumed --roots --json --with-inputs
             sigfactory stats [--json] [--frozen] [--evidence PATH] [PATH ...]
             sigfactory templates DIR
             sigfactory checked [--frozen] DIR
    TEXT

    #: (Array[String], IO, IO) -> Integer?
    def self.show(argv, out, err)
      if argv.empty?
        err.print COMMAND_LIST
        2
      elsif argv == ["--help"] || argv == ["-h"]
        out.print COMMAND_LIST
        0
      end
    end
  end
end
