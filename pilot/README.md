# Oref application pilot

Can Oref cover a feature from server request to screen with less code than a
common alternative? This unpublished package answers with one small app written
twice. It uses the `oref` package of this repository.

## The app

Search articles page by page, mark a favorite, create, rename and delete an
article through a validated form, and switch accounts.
[Oref](lib/articles/oref_app.dart) and [Riverpod](lib/articles/riverpod_app.dart)
share the same [widgets and API](lib/articles/shared.dart) and pass the same
[fifteen behavior tests](test/articles_test.dart).

## Result

Lines exclude blanks, comments and the shared widgets.

| | Oref | Riverpod |
| --- | ---: | ---: |
| State | 37 | 203 |
| View | 76 | 82 |
| Total | 113 | 285 |

The saving is in state code. Oref builds in the coordination that the Riverpod
version writes by hand, with about 730 lines of library code. A Riverpod team
could move that coordination into shared helpers and close part of the gap.

The versions differ in three ways that the shared tests do not cover:

- Refreshing waits for the search delay in the Riverpod version.
- When a read overlaps an edit, Oref keeps the edit and takes the other new
  fields. The Riverpod version keeps its whole article.
- After a create, Oref reloads every page that was loaded. The Riverpod version
  returns to the first page.

This is one app by one author, who also designed the Oref API. Riverpod code
generation and experimental mutations were not used. Have a Riverpod user
review the comparison before publishing it.
