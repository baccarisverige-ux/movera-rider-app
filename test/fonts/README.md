# Test fonts

Inter, Poppins and Urbanist (SIL Open Font License 1.1), the static files
`google_fonts` downloads at run time (fonts.gstatic.com, by the hashes in
google_fonts 8.2.1). Only the widget tests load them
(`test/ride_selection/real_fonts.dart`), so goldens show real text widths
instead of Ahem boxes (TestFlight 92: cut names were invisible in Ahem).
Not bundled in the app.
