class AnilistGraphQL {
  AnilistGraphQL._();

  // Search anime query
  static const String searchAnime = r'''
    query SearchAnime($search: String, $page: Int, $perPage: Int) {
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          currentPage
          lastPage
          hasNextPage
        }
        media(search: $search, type: ANIME, sort: [POPULARITY_DESC, SCORE_DESC]) {
          id
          title {
            romaji
            english
            native
          }
          description
          coverImage {
            large
            medium
          }
          bannerImage
          genres
          averageScore
          popularity
          episodes
          season
          seasonYear
          status
          type
          format
          countryOfOrigin
          favourites
          startDate {
            year
            month
            day
          }
        }
      }
    }
  ''';

  // Search manga query
  static const String searchManga = r'''
    query SearchManga($search: String, $page: Int, $perPage: Int) {
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          currentPage
          lastPage
          hasNextPage
        }
        media(search: $search, type: MANGA, sort: [POPULARITY_DESC, SCORE_DESC]) {
          id
          title {
            romaji
            english
            native
          }
          description
          coverImage {
            large
            medium
          }
          bannerImage
          genres
          averageScore
          popularity
          chapters
          volumes
          status
          type
          format
          countryOfOrigin
          favourites
          startDate {
            year
            month
            day
          }
        }
      }
    }
  ''';

  // Get anime details
  static const String getAnimeDetails = r'''
    query GetAnimeDetails($id: Int) {
      Media(id: $id, type: ANIME) {
        id
        title {
          romaji
          english
          native
        }
        description
        coverImage {
          large
          medium
        }
        bannerImage
        genres
        averageScore
        popularity
        episodes
        season
        seasonYear
        status
        type
        format
        countryOfOrigin
        favourites
        studios {
          nodes {
            name
          }
        }
        startDate {
          year
          month
          day
        }
        endDate {
          year
          month
          day
        }
        duration
        source
        trailer {
          id
          site
        }
        characters(sort: ROLE, page: 1, perPage: 6) {
          edges {
            node {
              id
              name {
                full
              }
              image {
                large
              }
            }
            role
          }
        }
        recommendations(sort: RATING_DESC, perPage: 10) {
          nodes {
            mediaRecommendation {
              id
              title {
                romaji
                english
              }
              coverImage {
                large
              }
              type
              averageScore
            }
          }
        }
      }
    }
  ''';

  // Get manga details
  static const String getMangaDetails = r'''
    query GetMangaDetails($id: Int) {
      Media(id: $id, type: MANGA) {
        id
        title {
          romaji
          english
          native
        }
        description
        coverImage {
          large
          medium
        }
        bannerImage
        genres
        averageScore
        popularity
        chapters
        volumes
        status
        type
        format
        countryOfOrigin
        favourites
        staff(sort: ROLE, page: 1, perPage: 6) {
          edges {
            node {
              id
              name {
                full
              }
              image {
                large
              }
            }
            role
          }
        }
        startDate {
          year
          month
          day
        }
        endDate {
          year
          month
          day
        }
        source
        recommendations(sort: RATING_DESC, perPage: 10) {
          nodes {
            mediaRecommendation {
              id
              title {
                romaji
                english
              }
              coverImage {
                large
              }
              type
              averageScore
            }
          }
        }
      }
    }
  ''';

  // Get trending anime
  static const String getTrendingAnime = r'''
    query GetTrendingAnime($page: Int, $perPage: Int) {
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          currentPage
          lastPage
          hasNextPage
        }
        media(type: ANIME, sort: [TRENDING_DESC, POPULARITY_DESC], status_in: [RELEASING, FINISHED]) {
          id
          title {
            romaji
            english
          }
          coverImage {
            large
            medium
          }
          bannerImage
          genres
          averageScore
          popularity
          episodes
          status
          season
          seasonYear
          favourites
        }
      }
    }
  ''';

  // Get popular anime
  static const String getPopularAnime = r'''
    query GetPopularAnime($page: Int, $perPage: Int) {
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          currentPage
          lastPage
          hasNextPage
        }
        media(type: ANIME, sort: POPULARITY_DESC) {
          id
          title {
            romaji
            english
          }
          coverImage {
            large
            medium
          }
          bannerImage
          genres
          averageScore
          popularity
          episodes
          status
          season
          seasonYear
          favourites
        }
      }
    }
  ''';

  // Get top rated anime
  static const String getTopRatedAnime = r'''
    query GetTopRatedAnime($page: Int, $perPage: Int) {
      Page(page: $page, perPage: $perPage) {
        pageInfo {
          total
          currentPage
          lastPage
          hasNextPage
        }
        media(type: ANIME, sort: SCORE_DESC, minimumScore: 70) {
          id
          title {
            romaji
            english
          }
          coverImage {
            large
            medium
          }
          bannerImage
          genres
          averageScore
          popularity
          episodes
          status
          season
          seasonYear
          favourites
        }
      }
    }
  ''';

  // Get genre list
  static const String getGenreList = r'''
    query {
      GenreCollection
    }
  ''';
}
