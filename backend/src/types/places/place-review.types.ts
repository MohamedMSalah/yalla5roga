import type { place_review_reports_reason, place_reviews_moderation_status } from "@prisma/client";

export interface PlaceReview {
  id: string;
  placeId: string;
  rating: number;
  reviewText: string | null;
  createdAt: Date;
  updatedAt: Date;
  isMine: boolean;
  reviewer: { name: string; avatarUrl: string | null };
  images: { mediaId: string; url: string }[];
  moderationStatus?: place_reviews_moderation_status;
}

export interface PlaceRatingStatistics {
  averageRating: number | null;
  ratingCount: number;
  updatedAt: Date | null;
  writtenReviewCount: number;
  distribution: Record<1 | 2 | 3 | 4 | 5, number>;
}

export type PlaceRatingInput = { rating: number; reviewText: string | null; imageIds?: string[] };
export type ReviewPageKey = { createdAt: Date; id: string; rating?: number };
export type ReviewSort = "recent" | "highest" | "lowest";
export type ReportReason = place_review_reports_reason;
