import PROOF.FileIntegrity
import PROOF.SaveSafety
import PROOF.Privacy
import PROOF.FilePrivacy
import PROOF.Resources
import PROOF.Encoding
import PROOF.Editing
import PROOF.Navigation

#check (LeanEditProofs.loaded_unchanged_bytes : LeanEditSpec.loaded_unchanged_bytes)
#print axioms LeanEditProofs.loaded_unchanged_bytes
#check (LeanEditProofs.unchanged_reload : LeanEditSpec.unchanged_reload)
#print axioms LeanEditProofs.unchanged_reload
#check (LeanEditProofs.unchanged_reload_io : LeanEditSpec.unchanged_reload_io)
#print axioms LeanEditProofs.unchanged_reload_io
#check (LeanEditProofs.decode_records_original : LeanEditSpec.decode_records_original)
#print axioms LeanEditProofs.decode_records_original
#check (LeanEditProofs.successful_decode_io : LeanEditSpec.successful_decode_io)
#print axioms LeanEditProofs.successful_decode_io
#check (LeanEditProofs.unchanged_bytes : LeanEditSpec.unchanged_bytes)
#print axioms LeanEditProofs.unchanged_bytes
#check (LeanEditProofs.unchanged_without_original : LeanEditSpec.unchanged_without_original)
#print axioms LeanEditProofs.unchanged_without_original
#check (LeanEditProofs.utf8_roundtrip : LeanEditSpec.utf8_roundtrip)
#print axioms LeanEditProofs.utf8_roundtrip
#check (LeanEditProofs.invalid_utf8_rejected : LeanEditSpec.invalid_utf8_rejected)
#print axioms LeanEditProofs.invalid_utf8_rejected
#check (LeanEditProofs.absent_document_is_empty : LeanEditSpec.absent_document_is_empty)
#print axioms LeanEditProofs.absent_document_is_empty
#check (LeanEditProofs.prepared_save_reloads : LeanEditSpec.prepared_save_reloads)
#print axioms LeanEditProofs.prepared_save_reloads
#check (LeanEditProofs.prepared_save_preserves_text : LeanEditSpec.prepared_save_preserves_text)
#print axioms LeanEditProofs.prepared_save_preserves_text
#check (LeanEditProofs.prepared_save_remembers_bytes : LeanEditSpec.prepared_save_remembers_bytes)
#print axioms LeanEditProofs.prepared_save_remembers_bytes
#check (LeanEditProofs.decoded_document_path : LeanEditSpec.decoded_document_path)
#print axioms LeanEditProofs.decoded_document_path
#check (LeanEditProofs.lossless_writer_result : LeanEditSpec.lossless_writer_result)
#print axioms LeanEditProofs.lossless_writer_result
#check (LeanEditProofs.successful_save_certificate : LeanEditSpec.successful_save_certificate)
#print axioms LeanEditProofs.successful_save_certificate
#check (LeanEditProofs.saved_file_unchanged_reload : LeanEditSpec.saved_file_unchanged_reload)
#print axioms LeanEditProofs.saved_file_unchanged_reload
#check (LeanEditProofs.saveDocument_decomposition : LeanEditSpec.saveDocument_decomposition)
#print axioms LeanEditProofs.saveDocument_decomposition
#check (LeanEditProofs.rejected_save_is_error : LeanEditSpec.rejected_save_is_error)
#print axioms LeanEditProofs.rejected_save_is_error
#check (LeanEditProofs.conflict_iff : LeanEditSpec.conflict_iff)
#print axioms LeanEditProofs.conflict_iff
#check (LeanEditProofs.same_path_conflict_iff : LeanEditSpec.same_path_conflict_iff)
#print axioms LeanEditProofs.same_path_conflict_iff
#check (LeanEditProofs.save_as_existing_conflicts : LeanEditSpec.save_as_existing_conflicts)
#print axioms LeanEditProofs.save_as_existing_conflicts
#check (LeanEditProofs.deleted_file_conflicts : LeanEditSpec.deleted_file_conflicts)
#print axioms LeanEditProofs.deleted_file_conflicts
#check (LeanEditProofs.new_file_allowed : LeanEditSpec.new_file_allowed)
#print axioms LeanEditProofs.new_file_allowed
#check (LeanEditProofs.explicit_overwrite_allowed : LeanEditSpec.explicit_overwrite_allowed)
#print axioms LeanEditProofs.explicit_overwrite_allowed
#check (LeanEditProofs.local_shell_rejected : LeanEditSpec.local_shell_rejected)
#print axioms LeanEditProofs.local_shell_rejected
#check (LeanEditProofs.local_print_rejected : LeanEditSpec.local_print_rejected)
#print axioms LeanEditProofs.local_print_rejected
#check (LeanEditProofs.remote_file_rejected : LeanEditSpec.remote_file_rejected)
#print axioms LeanEditProofs.remote_file_rejected
#check (LeanEditProofs.admitted_file_is_local : LeanEditSpec.admitted_file_is_local)
#print axioms LeanEditProofs.admitted_file_is_local
#check (LeanEditProofs.local_export_rejected : LeanEditSpec.local_export_rejected)
#print axioms LeanEditProofs.local_export_rejected
#check (LeanEditProofs.unrestricted_export : LeanEditSpec.unrestricted_export)
#print axioms LeanEditProofs.unrestricted_export
#check (LeanEditProofs.local_clipboard_route : LeanEditSpec.local_clipboard_route)
#print axioms LeanEditProofs.local_clipboard_route
#check (LeanEditProofs.local_clipboard_read : LeanEditSpec.local_clipboard_read)
#print axioms LeanEditProofs.local_clipboard_read
#check (LeanEditProofs.local_clipboard_write : LeanEditSpec.local_clipboard_write)
#print axioms LeanEditProofs.local_clipboard_write
#check (LeanEditProofs.local_copy_private : LeanEditSpec.local_copy_private)
#print axioms LeanEditProofs.local_copy_private
#check (LeanEditProofs.local_cut_private : LeanEditSpec.local_cut_private)
#print axioms LeanEditProofs.local_cut_private
#check (LeanEditProofs.tcl_private_clipboard_read : LeanEditSpec.tcl_private_clipboard_read)
#print axioms LeanEditProofs.tcl_private_clipboard_read
#check (LeanEditProofs.tcl_private_clipboard_clear : LeanEditSpec.tcl_private_clipboard_clear)
#print axioms LeanEditProofs.tcl_private_clipboard_clear
#check (LeanEditProofs.write_permission_classification : LeanEditSpec.write_permission_classification)
#print axioms LeanEditProofs.write_permission_classification
#check (LeanEditProofs.other_file_writes_rejected : LeanEditSpec.other_file_writes_rejected)
#print axioms LeanEditProofs.other_file_writes_rejected
#check (LeanEditProofs.unrequested_document_write_rejected : LeanEditSpec.unrequested_document_write_rejected)
#print axioms LeanEditProofs.unrequested_document_write_rejected
#check (LeanEditProofs.disabled_preferences_write_rejected : LeanEditSpec.disabled_preferences_write_rejected)
#print axioms LeanEditProofs.disabled_preferences_write_rejected
#check (LeanEditProofs.native_write_policy_connection : LeanEditSpec.native_write_policy_connection)
#print axioms LeanEditProofs.native_write_policy_connection
#check (LeanEditProofs.native_unknown_write_rejected : LeanEditSpec.native_unknown_write_rejected)
#print axioms LeanEditProofs.native_unknown_write_rejected
#check (LeanEditProofs.preferences_default_on : LeanEditSpec.preferences_default_on)
#print axioms LeanEditProofs.preferences_default_on
#check (LeanEditProofs.preferences_off_no_effect : LeanEditSpec.preferences_off_no_effect)
#print axioms LeanEditProofs.preferences_off_no_effect
#check (LeanEditProofs.actual_preferences_off_no_write : LeanEditSpec.actual_preferences_off_no_write)
#print axioms LeanEditProofs.actual_preferences_off_no_write
#check (LeanEditProofs.preferences_payload_only : LeanEditSpec.preferences_payload_only)
#print axioms LeanEditProofs.preferences_payload_only
#check (LeanEditProofs.preferences_font_bounded : LeanEditSpec.preferences_font_bounded)
#print axioms LeanEditProofs.preferences_font_bounded
#check (LeanEditProofs.budget_rejects_without_effects : LeanEditSpec.budget_rejects_without_effects)
#print axioms LeanEditProofs.budget_rejects_without_effects
#check (LeanEditProofs.oversized_file_rejected : LeanEditSpec.oversized_file_rejected)
#print axioms LeanEditProofs.oversized_file_rejected
#check (LeanEditProofs.special_file_rejected : LeanEditSpec.special_file_rejected)
#print axioms LeanEditProofs.special_file_rejected
#check (LeanEditProofs.native_file_policy_connection : LeanEditSpec.native_file_policy_connection)
#print axioms LeanEditProofs.native_file_policy_connection
#check (LeanEditProofs.admitted_file_size : LeanEditSpec.admitted_file_size)
#print axioms LeanEditProofs.admitted_file_size
#check (LeanEditProofs.admitted_file_regular : LeanEditSpec.admitted_file_regular)
#print axioms LeanEditProofs.admitted_file_regular
#check (LeanEditProofs.bounded_append_rejects : LeanEditSpec.bounded_append_rejects)
#print axioms LeanEditProofs.bounded_append_rejects
#check (LeanEditProofs.bounded_append_content : LeanEditSpec.bounded_append_content)
#print axioms LeanEditProofs.bounded_append_content
#check (LeanEditProofs.bounded_append_size : LeanEditSpec.bounded_append_size)
#print axioms LeanEditProofs.bounded_append_size
#check (LeanEditProofs.admitted_iff : LeanEditSpec.admitted_iff)
#print axioms LeanEditProofs.admitted_iff
#check (LeanEditProofs.admitted_sum_bounds : LeanEditSpec.admitted_sum_bounds)
#print axioms LeanEditProofs.admitted_sum_bounds
#check (LeanEditProofs.budget_accepts : LeanEditSpec.budget_accepts)
#print axioms LeanEditProofs.budget_accepts
#check (LeanEditProofs.changed_bom_encoding : LeanEditSpec.changed_bom_encoding)
#print axioms LeanEditProofs.changed_bom_encoding
#check (LeanEditProofs.changed_no_bom_encoding : LeanEditSpec.changed_no_bom_encoding)
#print axioms LeanEditProofs.changed_no_bom_encoding
#check (LeanEditProofs.changed_bom_prefix : LeanEditSpec.changed_bom_prefix)
#print axioms LeanEditProofs.changed_bom_prefix
#check (LeanEditProofs.changed_bom_size : LeanEditSpec.changed_bom_size)
#print axioms LeanEditProofs.changed_bom_size
#check (LeanEditProofs.indent_roundtrip : LeanEditSpec.indent_roundtrip)
#print axioms LeanEditProofs.indent_roundtrip
#check (LeanEditProofs.indent_zero : LeanEditSpec.indent_zero)
#print axioms LeanEditProofs.indent_zero
#check (LeanEditProofs.indent_line_roundtrip : LeanEditSpec.indent_line_roundtrip)
#print axioms LeanEditProofs.indent_line_roundtrip
#check (LeanEditProofs.indent_line_zero : LeanEditSpec.indent_line_zero)
#print axioms LeanEditProofs.indent_line_zero
#check (LeanEditProofs.word_navigation_bounded : LeanEditSpec.word_navigation_bounded)
#print axioms LeanEditProofs.word_navigation_bounded
#check (LeanEditProofs.word_forward_bounds : LeanEditSpec.word_forward_bounds)
#print axioms LeanEditProofs.word_forward_bounds
#check (LeanEditProofs.word_backward_bounds : LeanEditSpec.word_backward_bounds)
#print axioms LeanEditProofs.word_backward_bounds
#check (LeanEditProofs.slice_length : LeanEditSpec.slice_length)
#print axioms LeanEditProofs.slice_length
#check (LeanEditProofs.slice_bounded : LeanEditSpec.slice_bounded)
#print axioms LeanEditProofs.slice_bounded
#check (LeanEditProofs.slice_no_growth : LeanEditSpec.slice_no_growth)
#print axioms LeanEditProofs.slice_no_growth
#check (LeanEditProofs.slice_reversed_empty : LeanEditSpec.slice_reversed_empty)
#print axioms LeanEditProofs.slice_reversed_empty

#check (LeanEditProofs.preferences_path_fixed : LeanEditSpec.preferences_path_fixed)
#print axioms LeanEditProofs.preferences_path_fixed
#check (LeanEditProofs.preferences_payload_valid : LeanEditSpec.preferences_payload_valid)
#print axioms LeanEditProofs.preferences_payload_valid

#check (LeanEditProofs.prepare_save_ok_iff : LeanEditSpec.prepare_save_ok_iff)
#print axioms LeanEditProofs.prepare_save_ok_iff
#check (LeanEditProofs.unedited_prepare_exact : LeanEditSpec.unedited_prepare_exact)
#print axioms LeanEditProofs.unedited_prepare_exact
#check (LeanEditProofs.library_invalid_utf8_rejected : LeanEditSpec.library_invalid_utf8_rejected)
#print axioms LeanEditProofs.library_invalid_utf8_rejected
#check (LeanEditProofs.document_utf8_validity : LeanEditSpec.document_utf8_validity)
#print axioms LeanEditProofs.document_utf8_validity
#check (LeanEditProofs.indent_text_positive : LeanEditSpec.indent_text_positive)
#print axioms LeanEditProofs.indent_text_positive
#check (LeanEditProofs.word_navigation_clamps : LeanEditSpec.word_navigation_clamps)
#print axioms LeanEditProofs.word_navigation_clamps
#check (LeanEditProofs.tcl_private_clipboard_append : LeanEditSpec.tcl_private_clipboard_append)
#print axioms LeanEditProofs.tcl_private_clipboard_append
#check (LeanEditProofs.store_preferences_on : LeanEditSpec.store_preferences_on)
#print axioms LeanEditProofs.store_preferences_on
#check (LeanEditProofs.file_allowed_iff : LeanEditSpec.file_allowed_iff)
#print axioms LeanEditProofs.file_allowed_iff
#check (LeanEditProofs.bounded_append_succeeds_iff : LeanEditSpec.bounded_append_succeeds_iff)
#print axioms LeanEditProofs.bounded_append_succeeds_iff

-- Merged primary promises; each component remains independently audited.
#check (LeanEditProofs.indentation_preserves_text : LeanEditSpec.indentation_preserves_text)
#print axioms LeanEditProofs.indentation_preserves_text
#check (LeanEditProofs.edited_file_format : LeanEditSpec.edited_file_format)
#print axioms LeanEditProofs.edited_file_format
#check (LeanEditProofs.save_and_reload_preserves_document : LeanEditSpec.save_and_reload_preserves_document)
#print axioms LeanEditProofs.save_and_reload_preserves_document
#check (LeanEditProofs.unedited_document_roundtrip : LeanEditSpec.unedited_document_roundtrip)
#print axioms LeanEditProofs.unedited_document_roundtrip
#check (LeanEditProofs.word_navigation_safety : LeanEditSpec.word_navigation_safety)
#print axioms LeanEditProofs.word_navigation_safety
#check (LeanEditProofs.save_conflict_protection : LeanEditSpec.save_conflict_protection)
#print axioms LeanEditProofs.save_conflict_protection
#check (LeanEditProofs.save_conflict_admission : LeanEditSpec.save_conflict_admission)
#print axioms LeanEditProofs.save_conflict_admission
#check (LeanEditProofs.local_clipboard_isolation : LeanEditSpec.local_clipboard_isolation)
#print axioms LeanEditProofs.local_clipboard_isolation
#check (LeanEditProofs.authorized_file_writes_only : LeanEditSpec.authorized_file_writes_only)
#print axioms LeanEditProofs.authorized_file_writes_only
#check (LeanEditProofs.preferences_persistence_control : LeanEditSpec.preferences_persistence_control)
#print axioms LeanEditProofs.preferences_persistence_control
#check (LeanEditProofs.preferences_content_and_location : LeanEditSpec.preferences_content_and_location)
#print axioms LeanEditProofs.preferences_content_and_location
#check (LeanEditProofs.local_shell_and_print_rejected : LeanEditSpec.local_shell_and_print_rejected)
#print axioms LeanEditProofs.local_shell_and_print_rejected
#check (LeanEditProofs.file_admission_safety : LeanEditSpec.file_admission_safety)
#print axioms LeanEditProofs.file_admission_safety
#check (LeanEditProofs.bounded_shell_output : LeanEditSpec.bounded_shell_output)
#print axioms LeanEditProofs.bounded_shell_output

#check (LeanEditProofs.document_utf8_decoding : LeanEditSpec.document_utf8_decoding)
#print axioms LeanEditProofs.document_utf8_decoding
