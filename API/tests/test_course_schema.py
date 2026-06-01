from app.schemas.course_schema import CourseMetadata


def test_parse_category_prefers_explicit_value():
    parsed = CourseMetadata.parse_category("art")
    assert parsed == CourseMetadata.Category.ART


def test_infer_category_classifies_legacy_science_course():
    inferred = CourseMetadata.infer_category(
        course_title="Introduction to Algebra",
        course_description="Learn equations, formulas, and statistics basics.",
        course_details=["solving equations", "geometry review"],
    )

    assert inferred == CourseMetadata.Category.SCIENCE


def test_infer_category_classifies_legacy_language_course():
    inferred = CourseMetadata.infer_category(
        course_title="French Vocabulary Booster",
        course_description="Practice grammar, speaking, and reading.",
        course_details=["pronunciation drills", "translation practice"],
    )

    assert inferred == CourseMetadata.Category.LANGUAGE


def test_from_firestore_dict_infers_missing_category():
    metadata = CourseMetadata.from_firestore_dict(
        {
            "course_id": "course-1",
            "course_title": "Flutter Mobile Development",
            "course_description": "Build mobile apps with widgets and state.",
            "course_details": ["ui", "state management", "dart"],
            "starter_questions": [],
        }
    )

    assert metadata.category == CourseMetadata.Category.TECHNOLOGY
