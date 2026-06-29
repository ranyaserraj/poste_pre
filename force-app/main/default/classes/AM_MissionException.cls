/**
 * @class       AM_MissionException
 * @description Exception métier centralisée pour toutes les violations
 *              de règles de validation ou d'orchestration du processus
 *              de création de mission.
 *
 *              Transportée avec un message lisible + un errorCode machine-readable
 *              pour que le BFF Spring Boot puisse mapper sur un HTTP status sémantique.
 *
 * @pattern     Exception dédiée — pas de Exception générique dans les Services.
 * @prefix      AM_ (Assurance Missions)
 *
 * @author      MissionLife360
 * @version     2.0
 * @date        2025
 */
public class AM_MissionException extends Exception {

    /** Code d'erreur machine-readable retourné au BFF (ex : 'BRANCHE_INVALIDE') */
    public String errorCode { get; private set; }

    /**
     * Constructeur avec message fonctionnel + code erreur.
     * @param message    Message lisible humainement
     * @param errorCode  Code technique pour le BFF (SCREAMING_SNAKE_CASE)
     */
    public AM_MissionException(String message, String errorCode) {
        this(message);
        this.errorCode = errorCode;
    }
}