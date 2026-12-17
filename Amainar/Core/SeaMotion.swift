/// Whether the overlay's sea moves, or stands still as a single frame.
enum SeaMotion {
    static func animates(reduceMotion: Bool, lowPowerMode: Bool) -> Bool {
        !reduceMotion && !lowPowerMode
    }
}
