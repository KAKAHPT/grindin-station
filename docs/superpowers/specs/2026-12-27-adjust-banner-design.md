# Adjust the profile's banner (owner, 2026-12-27)

**Why**: a banner with words in it can fall under the person's name on `/p/:handle`, and nobody could move it.

**What the owner approved** (pictures of 2026-12-27): choosing a banner on the account opens "Adjust banner" at once; a
banner already there has the button "Adjust banner". The window has Phone | Computer, the profile's own top drawn small
with the person's picture and name on it, "Drag the picture to move it", a Zoom bar and one button, Save banner, which
saves the banner alone.

**Rules**
- Phone and computer are set apart: the phone shows an almost square cut, the computer a very wide one.
- What nobody touched stays exactly as it was: a profile without a place of its own, and the other screen when only one
  was set, keep today's cut and today's files.
- Only the profile: the organizer's card and page keep their own cut.
- A place belongs to one picture: another banner starts from the automatic cut.
- Closing the window saves nothing, the chosen file included. What is typed in the rest of the account stays typed.

**Approaches**: (1) *a place and a zoom, applied by CSS* (picked: one stored picture, any screen width, can be changed
again without a new upload); (2) cutting a new file on the server for each screen (a loss at each change, and a fixed
cut cannot follow the width of the screen); (3) cutting in the browser before the upload (loses the original).

**How a place is kept**: `users.banner_position` (jsonb): the picture's `key`, its `ratio` and, for `wide` and `phone`,
`x`, `y` (0 to 1) and `zoom` (1 to 3). `y` is the point of the picture that sits on a line just above the name: the name
is at a fixed distance from the top while the picture grows with the screen, so words above the name do not fall on it at
another width; a screen wider than the person's own draws the picture larger and may cut its top. `x` is a share of what hangs over the sides.

**Left out**: two-finger zoom, turning the picture, the organizer's page.
