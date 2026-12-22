# frozen_string_literal: true
# rbs_inline: enabled

require "set"

module Sigfactory
  # The names Ruby itself may call a method by, so that a rule which counts
  # the calls of a method knows of the ones no text shows. It is pure: a
  # name in, whether Ruby's own code may call it out. It knows no app and
  # no library outside Ruby.
  #
  # Ruby's C code calls a method by its name with rb_funcall and its kin,
  # and does not ask whether the method is private: `1 + cart` runs a
  # private Cart#coerce, `raise cart` a private Cart#exception, and a
  # finalizer a private call. Which of its names it calls on any object is
  # a question for a reader of C, and a list of the ones met so far is
  # always one short. So every name those sources hold as an ID counts,
  # which costs a type of a few methods that Ruby never calls.
  #
  # verification/dependencies/ruby_calls.rb writes NAMES. The sources of Ruby 3.4.10 and 4.0.6 give it.
  # initialize is left out: each rule reads the calls of new on its own.
  module RubyCalls
    NAMES = %w[
      _ _1 _2 _3 _4 _5 _6 _7 _8 _9 __activated_refinements__ __autoload__ __box_entry__ __builtin __classpath__ __defined_at__
      __goto__ __id__ __keyword_init__ __label__ __members__ __members_back__ __memory_view__ __recursive_key__
      __refined_class__ __refinements__ __send__ __tmp_classpath__ _activated _alloc _alone _dump _dump_data _fork _load
      _load_data _separator abbr abbreviation aborted abs add_jit_hook add_yjit_hook additional_certs address_resolve ajd alias
      alias_method allocate allowed_digests alpn_protocols alpn_select_cb and any? append_features arg args arguments at atime
      auth_tag_len backtrace base basename begin beginning_of_line? binmode binread binwrite birthtime bitblt block blockdev?
      blocking blocking_operation_wait bol? bool bottom branch_stub_hit branches break bt bt_locations buffer by bytes
      byteslice ca_certs ca_file ca_path call call_yjit_hooks callback_state canonical capacity casecmp category cause ceil
      cert cert_store certificate chain char chardev? chmod chomp chomp! chop chown chr chunk_categorize chunk_enumerable class
      class_options_help client_ca client_cert_cb clock_gettime clone close closed? coerce command_line compile compile_error
      compile_option= compressed config connect_timeout connection console const_added const_missing const_string
      convert_to_uri create_id critical= crl ctime data decode deconstruct deconstruct_keys deep_const_get default
      default_policy_id define_method delete denominator deprecated deprecation_warning desc destination_encoding
      destination_encoding_name detailed_message dig digest digest_length directory? dirname dispatch div divmod double
      double_heap dst? dup each each_byte each_char each_codepoint each_entry each_line easter_egg easter_egg_logo empty empty?
      encode encoding end end_document end_mapping end_sequence end_stream ensure ensure_shareable entries entry_stub_hit eof?
      eql? errno error error_bytes error_char error_code error_string errors escapeHTML eval event_location events exception
      excl exclude_end exclude_end? executable? executable_real? exist? exited expand_heap expand_path experimental extend
      extend_object extended external_encoding extname extra_chain_cert fast_fallback fdiv fiber fiber_interrupt file? fileno
      filepath filesystem find_timezone finish finite? fixed_anchor flatten! float floor flush fnmatch for for_fd force foreach
      freeze frozen_string_literal ftype full_message gem gen_time get_options_from_invocations getbyte getc gets getwd glob
      group grpowned? gsub gsub! half hash helpcontext helpfile hexdigest hostname hour hybrid include include? included
      incomplete_input indefinite_length indentation infinite? info inherited initialize_clone initialize_copy initialize_dup
      inspect inspect_sockaddr installation_parallelization instance_variables_to_inspect int int16_t int32_t int64_t int8_t
      integer? intern internal_encoding intptr_t io io_close io_pread io_pwrite io_read io_select io_wait io_write isdst
      issuer_certificate it iterations jd json_creatable? json_create kernel_sleep key key? key_set keylog_cb keyreq keyrest
      keyword_init lambda last_error= lchmod lchown length level license line line_width lineno lines link load_iseq loc local
      local_to_utc local_variables locale locals long long_long lstat lutime main main_script make_shareable
      make_shareable_copy marshal_dump marshal_load match match_platforms? matchee max mday memo memory_view mesg message
      metadata method method_added method_defined? method_missing method_removed method_undefined methods mgf1_hash microsecond
      millisecond min mkdir mon mon_initialize month move mtime name namespace nano_den nano_num nanosecond need_gvl new next
      nil nil? no_warning_require nokey nonblock= noreason normalize normalized? not npn_protocols npn_protocols_encoded
      npn_select_cb nsec numerator numeric object_id of offset oid= ole_types on_ on_cme_invalidate on_constant_ic_update
      on_constant_state_changed on_mixed_keys_hash on_tracing_invalidate_all on_update_references oneshot_lines open
      open_timeout opt optname or owned? p pack partial_script path performance period_for_utc pipe? plain pool pos pos=
      prepare_message prepend_features prepended print print_command prism private private? private_call? proc process_wait
      ptrdiff_t public putc puts quo r rand rationalize rb_control_frame_t rb_iseq_t read readable? readable_real?
      readagain_bytes readline readlines readlink readpartial real? realdirpath realpath receive receiver redo remainder
      remote_address remove_const remove_method rename renegotiation_cb req require rescue reset resolv_timeout resolving
      respond_to? respond_to_missing? rest result retry return reverse_each rewind rgengc_allow_full_mark rmdir round
      ruby2_keywords salt salt_length scalar scheduler_close scopes sec seek send serial_number session_get_cb
      session_id_context session_new_cb session_remove_cb set set_backtrace set_encoding setgid? setuid? short signm signo
      singleton_method_added singleton_method_removed singleton_method_undefined singletonclass size size? size_t sleep
      sliceafter_enum sliceafter_pat sliceafter_pred slicebefore_enumerable slicebefore_sep_pat slicebefore_sep_pred
      slicewhen_enum slicewhen_inverted slicewhen_pred socket? sort_by source_encoding source_encoding_name split ssize_t
      start_document start_mapping start_sequence start_stream stat status stderr step sticky? storage strategy strftime
      strict_unused_block sub sub! subject_certificate subject_request submicro subsec succ symbolize_names symlink symlink?
      sync_close sysopen tag tag_class tagging tcp_fast_fallback test_mode_settings
      the_answer_to_life_the_universe_and_everything timeout timeout_after tmp_dh_callback to to_a to_ary to_c to_der to_enum
      to_f to_hash to_i to_int to_io to_json to_open to_path to_proc to_ptr to_r to_regexp to_s to_str to_strio to_sym to_time
      top toward translate true_cause truncate try_convert type uintptr_t unblock uncompressed undef_method uniq unlink unpack
      unused_bits update usec utc utc_offset utc_to_local utime value value= variadic verify verify_callback
      verify_certificate_identity verify_depth verify_hostname verify_mode version void voidp wait warn
      warn_on_outdated_bundler warning wday win32_last_error= win32_last_socket_error= world_readable? world_writable?
      writable? writable_real? write year yield yield_value zero? zone
    ].to_set.freeze #: Set[String]

    # Whether Ruby may call a method of the name with no text that says so.
    # It calls an operator through the C function of its form.
    # @rbs name: String | Symbol
    #: (String | Symbol) -> bool
    def self.may_call?(name) = NAMES.include?(name.to_s) || !name.to_s.match?(/\A[[:alpha:]_]/)
  end
end
