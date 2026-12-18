import Foundation

public enum WebServiceFunction: String, CaseIterable, Sendable {
    case siteInfo = "core_webservice_get_site_info"
    case usersCourses = "core_enrol_get_users_courses"
    case courseContents = "core_course_get_contents"
    case assignments = "mod_assign_get_assignments"
    case submissionStatus = "mod_assign_get_submission_status"
    case quizzes = "mod_quiz_get_quizzes_by_courses"
    case quizUserAttempts = "mod_quiz_get_user_attempts"
    case actionEvents = "core_calendar_get_action_events_by_timesort"
    case forums = "mod_forum_get_forums_by_courses"
    case forumDiscussions = "mod_forum_get_forum_discussions"
    case discussionPosts = "mod_forum_get_discussion_posts"
    case conversations = "core_message_get_conversations"
    case conversationMessages = "core_message_get_conversation_messages"
    case popupNotifications = "message_popup_get_popup_notifications"
    case gradeItems = "gradereport_user_get_grade_items"
    case usersByField = "core_user_get_users_by_field"
}

public enum ForbiddenFunctions {

    public static let exact: Set<String> = [
        "mod_quiz_start_attempt", "mod_quiz_get_attempt_data", "mod_quiz_get_attempt_review",
        "mod_quiz_get_attempt_summary", "mod_quiz_process_attempt", "mod_quiz_save_attempt",
        "mod_assign_save_submission", "mod_assign_submit_for_grading", "core_files_upload",
        "core_message_send_instant_messages", "core_message_send_messages_to_conversation",
        "mod_forum_add_discussion", "mod_forum_add_discussion_post",
        "core_completion_update_activity_completion_status_manually",
        "tool_mobile_call_external_functions",
    ]

    static func matchesPattern(_ name: String) -> Bool {
        if name.contains("_view_") || name.hasSuffix("_view") { return true }
        if name.contains("_mark_") && name.contains("_read") { return true }
        if name.hasPrefix("core_user_update_") { return true }
        let writeVerbs = [
            "_save_", "_submit_", "_send_", "_add_", "_delete_", "_update_", "_create_",
            "_upload", "_start_attempt", "_process_attempt", "_get_attempt_",
            "_set_", "_toggle_", "_mute_", "_unmute_", "_block_", "_unblock_", "_override_",
            "_remove_", "_accept_", "_decline_", "_confirm_", "_reset_", "_call_external_",
        ]
        return writeVerbs.contains { name.contains($0) }
    }

    public static func matches(_ name: String) -> Bool {
        exact.contains(name) || matchesPattern(name)
    }
}
