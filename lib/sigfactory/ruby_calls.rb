# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # The names of the methods Ruby's own C code calls on a value, private
  # ones too: `1 + cart` runs a private coerce of Cart's. bin/ruby-calls
  # writes this file from the source of Ruby 3.4.7 and 4.0.6; no name
  # is added by hand.
  module RubyCalls
    NAMES = %w[
      % ** + - -@ / << <= <=> == >= Channel [] []= _activated _dump _dump_data _fork _load _load_data abbr
      abbreviation abs address_resolve ajd alias allocate any? append_features arg at atime backtrace basename begin
      binmode binread binwrite birthtime block blockdev? blocking_operation_wait bytes call canonical casecmp ceil
      chardev? chmod chomp chomp! chop chown clock_gettime clone close closed? coerce compile compile_error
      compile_option= const_added const_missing create_id critical= ctime data decode deconstruct deconstruct_keys
      deep_const_get default delete deprecation_warning detailed_message dig digest digest_length directory? dirname
      div divmod dst? dup each each_entry empty empty? encode end end_document end_mapping end_sequence end_stream
      ensure_shareable entries eql? errno escapeHTML event_location exception exclude_end? executable?
      executable_real? exist? expand_path extend extend_object extended external_encoding extname fdiv fiber
      fiber_interrupt file? fileno find_timezone finish finite? flatten! floor flush fnmatch for_fd force foreach
      freeze ftype full_message getbyte getc gets getwd glob grpowned? gsub gsub! hash helpcontext helpfile hexdigest
      hour include? included indentation infinite? inherited initialize initialize_clone initialize_copy
      initialize_dup inspect inspect_sockaddr instance_variables_to_inspect integer? internal_encoding io_close
      io_pread io_pwrite io_read io_select io_wait io_write jd json_creatable? json_create kernel_sleep key? lambda
      last_error= lchmod lchown length level line_width lineno link load_iseq local local_to_utc lstat lutime
      make_shareable make_shareable_copy marshal_dump marshal_load match max mday message method_defined?
      method_missing min mkdir mon month mtime name new next nonblock= nsec of oid= ole_types open optname owned?
      pack path period_for_utc pipe? pos pos= prepend_features prepended private private? proc process_wait puts quo
      rand rationalize read readable? readable_real? readlines readlink readpartial real? realdirpath realpath
      receiver remainder remote_address rename require reset respond_to? respond_to_missing? reverse_each rewind
      rmdir round scalar scheduler_close sec seek session_get_cb session_new_cb set_backtrace set_encoding setgid?
      setuid? size size? sleep socket? sort_by split start_document start_mapping start_sequence start_stream stat
      sticky? strftime sub sub! subsec succ symlink symlink? sysopen timeout_after to_a to_ary to_c to_der to_enum
      to_f to_hash to_i to_int to_io to_json to_open to_path to_proc to_ptr to_r to_regexp to_s to_str to_strio
      to_sym translate truncate try_convert type unblock uniq unlink unpack update utc utc_offset utc_to_local utime
      value value= verify verify_certificate_identity wait warn wday world_readable? world_writable? writable?
      writable_real? write year yield zero?
    ].freeze #: Array[String]
  end
end
