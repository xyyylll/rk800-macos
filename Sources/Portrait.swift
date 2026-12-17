import AppKit

// Artwork coordinates use the 600-unit design disc, y positive down.
// The static ink is cached once. All moving marks are drawn separately.
func inkColor(_ hex:Int)->CGColor {
    CGColor(srgbRed:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255,alpha:1)
}
let ink=inkColor(0x0b1c3b), paper=inkColor(0xf6efe7)
func pt(_ x:Double,_ y:Double)->CGPoint { CGPoint(x:x,y:y) }

private func outline(_ spec:String)->CGPath {
    let p=CGMutablePath()
    var it=spec.split(separator:" ").makeIterator()
    func point()->CGPoint { let x=Double(it.next()!)!; let y=Double(it.next()!)!; return pt(x,y) }
    while let op=it.next() {
        switch op {
        case "M":p.move(to:point())
        case "L":p.addLine(to:point())
        case "Q":let a=point();p.addQuadCurve(to:point(),control:a)
        case "C":let a=point(),b=point();p.addCurve(to:point(),control1:a,control2:b)
        case "Z":p.closeSubpath()
        default:preconditionFailure("Unexpected path command \(op)")
        }
    }
    return p
}
extension ClockOffLook {
    // In design coordinates, rotate about the upper neck. The collar stays put.
    var headTransform:CGAffineTransform {
        switch self {
        case .smile: return CGAffineTransform(translationX:0,y:14)
        case .tilt: return CGAffineTransform(translationX:430,y:500)
            .rotated(by:0.18).translatedBy(x:-430,y:-500)
        case .glasses: return .identity
        }
    }
}

enum PortraitContour {
    static let ears=outline("M 325 443 C 300 404 275 414 286 463 Q 299 516 330 502 L 345 480 Z M 534 432 C 553 395 580 404 573 454 Q 562 509 530 493 L 517 475 Z")
    static let face=outline("M 307 345 C 310 250 374 233 459 245 Q 559 246 547 386 L 533 471 C 530 491 524 503 510 517 C 490 537 460 563 447 567 Q 436 571 418 568 C 396 561 359 531 339 510 Q 329 498 323 475 L 308 407 Z")
}

func portraitBase(fixedOnly:Bool = false,look:ClockOffLook?=nil)->CGImage {
    let c=bitmap(1200)
    c.translateBy(x:0,y:1200); c.scaleBy(x:2,y:-2); c.translateBy(x:-126,y:-102)
    c.setLineCap(.round); c.setLineJoin(.round)
    func mark(_ s:String,_ fill:CGColor?=ink,_ w:Double=0,_ edge:CGColor=ink) {
        paint(outline(s),fill,w,edge)
    }
    func paint(_ path:CGPath,_ fill:CGColor?,_ w:Double=0,_ edge:CGColor=ink) {
        c.addPath(path);c.setLineWidth(w);c.setStrokeColor(edge)
        if let f=fill { c.setFillColor(f); c.drawPath(using:w>0 ? .fillStroke:.fill) }
        else { c.strokePath() }
    }
    let shade=inkColor(0xe6d9d1)
    c.addEllipse(in:CGRect(x:181,y:157,width:490,height:490));c.clip()
    // The jacket shows on either side of the two folded shirt points.
    mark("M 317 645 Q 336 615 344 591 L 360 582 L 505 580 L 521 589 Q 531 612 550 644 L 550 662 L 317 662 Z")
    mark("M 325 626 Q 337 609 344 591 L 351 587 M 515 586 L 521 589 Q 528 607 541 622",nil,4.6,paper)
    // The neck ends inside the collar. Its rear folds turn up behind it.
    mark("M 352 585 L 364 579 L 503 577 L 514 582 L 504 599 L 359 599 Z",shade,3)
    let neck="M 362 505 L 500 505 L 504 583 L 518 660 L 348 660 L 361 584 Z"
    c.saveGState()
    c.addPath(outline("M 345 500 L 524 500 L 510 601 L 449 633 L 418 633 L 353 601 Z"))
    c.clip()
    mark(neck,paper)
    c.saveGState()
    c.addPath(outline(neck)); c.clip()
    if look == .smile {c.translateBy(x:0,y:9)}
    mark("M 350 514 Q 386 575 446 591 Q 473 570 512 529 L 512 498 L 350 498 Z")
    c.restoreGState()
    mark(neck,nil,3.5)
    c.restoreGState()
    // Continuous rolled edges leave a narrow ivory bridge above the tie.
    mark("M 353 584 Q 381 602 424 619 Q 428 620 429 623 L 437 623 Q 438 620 442 619 Q 480 602 513 582 L 516 602 L 491 646 L 463 652 L 405 652 L 376 646 L 350 602 Z",paper,3.6)
    mark("M 354 590 L 353 601 L 375 635 L 359 601 Z M 511 588 L 513 601 L 494 633 L 507 601 Z",shade)
    mark("M 420 627 L 446 627 L 464 654 L 402 654 Z")
    // Ears and cheek contour.
    if let look {c.concatenate(look.headTransform)}
    paint(PortraitContour.ears,paper,4)
    mark("M 293 447 Q 300 420 317 449 Q 308 441 304 446 Q 299 466 315 478 L 307 479 Q 300 475 299 465 L 296 456 L 300 441 Z M 546 443 Q 557 415 564 439 L 558 434 L 553 440 Q 568 459 546 475 L 549 466 Q 558 451 547 458 L 543 453 L 550 447 Z")
    mark("M 311 485 Q 323 488 322 475 M 542 481 Q 550 480 554 476 M 563 445 L 561 454",nil,2.5)
    // A single jaw contour owns both the fill boundary and the final ink line.
    paint(PortraitContour.face,paper)
    c.saveGState()
    c.addPath(PortraitContour.face); c.clip()
    mark("M 320 448 C 341 506 383 542 420 569 L 329 547 Z M 536 453 C 523 507 485 537 447 568 L 548 536 Z",shade)
    c.restoreGState()
    paint(PortraitContour.face,nil,3.8)
    // Dark swept hair. The ivory breaks follow the direction of each lock.
    // Keep the highlight on the outside. A closed white stroke leaves slivers
    // between overlapping locks at the forehead and above the ears.
    let outerHair="M 319 435 Q 299 406 284 423 L 273 390 L 267 342 L 273 354 Q 265 307 302 274 L 284 287 Q 296 263 334 252 Q 343 214 402 194 L 387 203 Q 419 184 456 187 L 439 191 Q 500 191 544 228 L 532 225 Q 567 249 585 297 L 576 289 Q 594 333 560 411 Q 551 408 537 428"
    let hairline="L 535 432 C 541 381 548 314 482 272 L 475 279 L 477 267 L 465 275 L 460 270 L 447 276 L 448 270 L 432 282 C 416 275 397 270 375 281 L 383 275 Q 358 281 344 307 L 347 296 Q 329 312 325 333 L 326 321 C 311 353 316 399 319 435 Z"
    mark(outerHair+" "+hairline)
    mark(outerHair,nil,3.6,paper)
    mark("M 483 245 Q 504 253 490 297 Q 482 323 502 345 Q 478 331 486 301 Q 478 326 457 340 C 494 297 472 284 483 245 Z M 491 266 Q 509 346 519 324 Q 525 309 503 280 Q 531 309 521 329 Q 505 352 491 266 Z")
    mark("M 329 258 Q 341 215 401 197 Q 366 214 348 240 L 368 220 L 341 256 Z M 352 252 Q 375 210 411 202 Q 384 209 352 252 M 379 243 Q 396 203 436 192 Q 410 202 398 234 L 400 220 Z M 401 218 Q 420 185 472 200 L 443 198 L 459 204 Q 427 194 401 218 M 420 242 Q 429 207 462 214 Q 432 214 420 242 M 432 264 C 430 203 485 193 494 262 Q 476 208 455 225 Q 441 234 432 264 M 472 211 Q 514 211 544 247 Q 510 220 472 211 M 490 228 L 542 259 L 525 253 L 554 277 Q 518 262 490 228 M 529 270 Q 582 303 574 360 Q 573 318 529 270 M 539 297 Q 569 339 557 375 Q 562 330 539 297",paper)
    mark("M 274 327 Q 301 272 354 269 Q 303 281 274 327 M 279 348 Q 305 290 348 284 Q 305 299 279 348 M 280 362 Q 296 326 324 313 L 302 332 L 309 329 Z M 281 371 L 305 347 L 290 370 L 297 367 L 287 388 Z M 300 286 Q 326 248 383 267 Q 335 257 300 286 M 339 261 Q 375 250 410 270 Z M 304 400 Q 298 380 305 363 Z",paper)
    mark("M 338 240 Q 344 213 386 203 M 360 243 Q 394 195 430 194 M 398 208 L 420 199 M 411 232 Q 420 209 449 207 M 438 249 Q 449 214 467 222 M 488 207 Q 531 225 553 248 M 565 283 L 579 316 M 559 365 L 553 388 M 280 326 L 272 362 M 292 312 L 310 298 M 287 352 L 301 333 M 324 285 L 351 278",nil,2.1,paper)
    // Small diagnostic LED, hatching, nose and parted lips.
    if !fixedOnly {
        c.setStrokeColor(inkColor(0x54ceef));c.setLineWidth(4.8)
        c.strokeEllipse(in:CGRect(x:326,y:342,width:15,height:17))
    }
    c.saveGState()
    if look == .glasses {c.translateBy(x:0,y:-19)}
    mark("M 347 437 L 356 428 M 352 441 L 365 427 M 361 440 L 374 427 M 370 440 L 376 433 M 494 429 L 503 420 M 500 433 L 512 422 M 508 434 L 518 424 M 516 433 L 520 429",nil,1.35)
    c.restoreGState()
    mark("M 431 409 L 435 451 L 416 440 Z",ink,2.8)
    mark("M 420 437 L 430 418 M 422 440 L 432 425 M 426 442 L 432 432 M 430 445 L 433 440",nil,1.3,paper)
    if !fixedOnly {
        mark("M 420 498 Q 422 489 431 491 L 447 491 Q 452 491 454 498 Q 454 501 449 500 L 423 501 Q 420 501 420 498 Z",paper,3.8)
    }
    return c.makeImage()!
}
